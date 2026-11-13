"""Procedural props for Avto Tergovchi (Blender 5.1, headless, re-runnable).

    blender -b --python-exit-code 1 --python pipeline/props/make_props.py

-> game/assets/props/<id>.glb, props_palette.png, evidence_numbers.png, props.json

Every prop is modelled from real-world sizes (metres; Blender: Z up, front = -Y).
Road / street props: origin at the base centre on the ground (fence_section and
barrier_tape: at one end). Hand props (A): the vertices are exported already
in the people skeleton's REST space (assets-src/people/skeleton.json), where
the prop is held in the hand, plus `grip` = the prop's own frame relative to
the hand bone's rest frame. Review: pipeline/props/review_props.py.
"""
import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import propkit as pk  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "game", "assets", "props")
SKEL = json.load(open(os.path.join(ROOT, "assets-src", "people", "skeleton.json")))

M_ = "props_matte"
P_ = "props_paint"
ME = "props_metal"
G_ = "props_gloss"
R_ = "reflective"
EV = "evidence_marker"


def bone_rest(name):
	r = SKEL["rest"][name]
	M = Matrix.Identity(4)
	for i in range(3):
		M[i][0], M[i][1], M[i][2], M[i][3] = r["x_axis"][i], r["y_axis"][i], r["z_axis"][i], r["head"][i]
	return M


def grip_matrix(t, rot=None, eul=(0, 0, 0)):
	R = Matrix(rot).to_4x4() if rot else Euler([math.radians(a) for a in eul], "XYZ").to_matrix().to_4x4()
	return Matrix.Translation(t) @ R


# ---------------------------------------------------------------------------
# Hand props. Hand bone frame (both hands, rest = T-pose): +Y = towards the
# fingertips, -Z = palm normal, thumb at -X (RightHand) / +X (LeftHand).
# Template hand: palm from y ~0.0 to 0.11, fingers to y ~0.21, palm surface
# at z ~ -0.036, hand width x -0.045..0.045.
# ---------------------------------------------------------------------------
GRIPS = {
	# baton: own frame origin = handle end, +Y = to the tip; handle along the palm
	"baton": dict(bone="RightHand", t=(0.0, -0.005, -0.052), eul=(4, 0, 20)),
	# phone: own frame origin = centre, long axis Y, screen = -Z (faces away from the palm)
	"phone": dict(bone="RightHand", t=(0.02, 0.075, -0.040), eul=(0, 0, -35)),
	# papers: own frame origin = booklet's bottom centre, stack along +Z -> away from the palm
	"papers": dict(bone="RightHand", t=(0.004, 0.085, -0.034), eul=(0, 180, 0)),
	# tablet: own frame origin = centre, long axis Y, screen = -Z (up, away from the palm); the hand is
	# under the back strap. talk_alt's LEFT hand is a fist on the hip (a tablet there cuts into the hip), the
	# right hand gestures palm-up at waist height, so the tablet rests on the RIGHT palm.
	"tablet": dict(bone="RightHand", t=(0.0, 0.11, -0.045), eul=(0, 0, 0)),
}


def baton():
	k = pk.Kit()
	L, r = 0.48, 0.0145
	hl = 0.10   # black handle with an end knob
	prof = [(0.0, 0.0), (0.012, 0.0), (0.0175, 0.006), (0.0175, 0.016), (0.016, 0.022), (0.016, hl), (r, hl + 0.004)]
	parts = [(M_, "black")] * 6
	n = 7      # white / black bands, white at both ends
	seg = (L - 0.006 - (hl + 0.004)) / n
	for i in range(n):
		prof.append((r, hl + 0.004 + seg * (i + 1)))
		parts.append((G_, "white") if i % 2 == 0 else (M_, "black"))
	prof.append((0.0, L))
	parts.append((G_, "white"))
	k.lathe(prof, 8, parts, cap0=False, cap1=False, phase=math.pi / 8)
	# lathe is about Z; the baton's own frame has its axis on +Y
	k.transform(Matrix.Rotation(-math.pi / 2, 4, "X"))
	return k, dict(size_note="0.48 m long, 3 cm diameter (3.5 cm handle knob)")


def phone():
	k = pk.Kit()
	w, l, t = 0.072, 0.150, 0.008
	c = 0.008   # corner cut
	outline = [(-w / 2 + c, -l / 2), (w / 2 - c, -l / 2), (w / 2, -l / 2 + c), (w / 2, l / 2 - c),
		(w / 2 - c, l / 2), (-w / 2 + c, l / 2), (-w / 2, l / 2 - c), (-w / 2, -l / 2 + c)]
	k.prism(outline, -t / 2 + 0.0008, t / 2, "z", M_, "phone_body", cap_a=False)
	# glass front (screen side, -Z), a hair proud of the frame
	k.prism(outline, -t / 2, -t / 2 + 0.0008, "z", G_, "glass", cap_b=False)
	# camera bump on the back
	k.box((-0.016, 0.052, t / 2 + 0.0006), (0.022, 0.026, 0.0012), G_, "glass", skip=("-z",))
	return k, dict(size_note="15 x 7.2 x 0.8 cm")


def papers():
	k = pk.Kit()
	W, L, T = 0.088, 0.125, 0.006
	cov = 0.0007
	# passport booklet: covers + page block (spine on -X)
	k.box((0, 0, cov / 2), (W, L, cov), M_, "passport")
	k.box((0, 0, T - cov / 2), (W, L, cov), M_, "passport")
	k.box((-W / 2 + 0.0015, 0, T / 2), (0.003, L, T - 2 * cov), M_, "passport", skip=("+x",))
	k.box((0.0012, 0, T / 2), (W - 0.0045, L - 0.003, T - 2 * cov), M_, "pages", skip=("-x",))
	# a plain gold-ish rectangle on the cover instead of any emblem / text
	k.box((0.0, 0.012, T + 0.00005), (0.03, 0.03, 0.0001), M_, "gold", skip=("-z",))
	# plastic card (ID-1 size), turned a little, sticking out of the booklet's end
	cw, cl, ct = 0.054, 0.0856, 0.00076
	Mc = Matrix.Translation((0.006, 0.035, T + 0.0002 + ct / 2)) @ Matrix.Rotation(math.radians(-8), 4, "Z")
	k.box((0, 0, 0), (cw, cl, ct), G_, "card", M=Mc)
	k.box((0, cl / 2 - 0.009, ct / 2 + 0.00004), (cw, 0.014, 0.00008), G_, "card_band", M=Mc, skip=("-z",))
	k.box((-0.012, -0.012, ct / 2 + 0.00004), (0.022, 0.028, 0.00008), G_, "card_photo", M=Mc, skip=("-z",))
	return k, dict(size_note="booklet 12.5 x 8.8 x 0.6 cm + card 8.56 x 5.4 cm")


def tablet():
	k = pk.Kit()
	W, L, T = 0.170, 0.250, 0.012
	c = 0.014
	outline = [(-W / 2 + c, -L / 2), (W / 2 - c, -L / 2), (W / 2, -L / 2 + c), (W / 2, L / 2 - c),
		(W / 2 - c, L / 2), (-W / 2 + c, L / 2), (-W / 2, L / 2 - c), (-W / 2, -L / 2 + c)]
	k.prism(outline, -T / 2, T / 2, "z", M_, "case")
	# screen (front = -Z), inset 1.6 cm bezel
	sw, sl = W - 0.030, L - 0.040
	k.box((0, 0.002, -T / 2 - 0.0004), (sw, sl, 0.0008), G_, "glass", skip=("+z",))
	# rubber corner bumpers
	for sx in (-1, 1):
		for sy in (-1, 1):
			Mb = Matrix.Translation((sx * (W / 2 - 0.012), sy * (L / 2 - 0.012), 0)) @ \
				Matrix.Rotation(math.radians(45 * sx * sy), 4, "Z")
			k.box((0, 0, 0), (0.024, 0.040, T + 0.006), M_, "rubber", M=Mb)
	# hand strap on the back
	k.box((0, 0, T / 2 + 0.003), (0.06, 0.16, 0.006), M_, "rubber", skip=("-z",))
	# small round home button bezel area (just a darker square)
	k.box((0, -L / 2 + 0.011, -T / 2 - 0.0002), (0.012, 0.006, 0.0004), M_, "dark_grey", skip=("+z",))
	return k, dict(size_note="25 x 17 x 1.2 cm (1.8 cm at the corner bumpers)")


# ---------------------------------------------------------------------------
# Road / patrol props (origin at the base centre, on the ground, front -Y)
# ---------------------------------------------------------------------------
def cone():
	k = pk.Kit()
	s, cut, tb = 0.34, 0.045, 0.03
	h = s / 2
	base = [(-h + cut, -h), (h - cut, -h), (h, -h + cut), (h, h - cut), (h - cut, h), (-h + cut, h), (-h, h - cut),
		(-h, -h + cut)]
	k.prism(base, 0.0, tb, "z", M_, "rubber")
	H, r0, r1 = 0.52, 0.135, 0.028

	def r(z):
		return r0 + (r1 - r0) * (z - tb) / (H - tb)
	zs = [tb, 0.045, 0.20, 0.26, 0.31, 0.41, H]
	prof = [(0.152, tb), (r(0.045), 0.045)] + [(r(z), z) for z in zs[2:]]
	parts = [(M_, "orange"), (M_, "orange"), (R_, "white"), (M_, "orange"), (R_, "white"), (M_, "orange")]
	k.lathe(prof, 12, parts, cap0=False, cap1=True, cap_sw="orange")
	return k, dict(size_note="52 cm high, 34 x 34 cm base", origin="base centre on the ground")


def warning_triangle():
	k = pk.Kit()
	side, t = 0.45, 0.012
	rin = side / (2 * math.sqrt(3))
	loops = []
	for inr in (rin, rin - 0.045, rin - 0.070):
		R = 2 * inr
		loops.append([(R * math.cos(math.radians(a)), R * math.sin(math.radians(a))) for a in (90, 210, 330)])
	# frame in its own plane (u = x, v = z), centroid at 0, then tilted back about its bottom edge
	tilt = Matrix.Translation((0, 0.03, 0.075)) @ Matrix.Rotation(math.radians(-12), 4, "X") @ \
		Matrix.Translation((0, 0, rin))

	def V(p, y):
		return tilt @ Vector((p[0], y, p[1]))
	verts = []
	for lp in loops:
		for y in (-t / 2, t / 2):
			verts.append([V(p, y) for p in lp])
	# verts[loop*2 + side][corner]
	base = len(k.v)
	for ring in verts:
		k.v.extend(ring)

	def I(loop, sd, c):
		return base + (loop * 2 + sd) * 3 + c % 3
	for c in range(3):
		# front (-Y): outer reflective band, inner fluorescent band
		k.face([I(0, 0, c), I(0, 0, c + 1), I(1, 0, c + 1), I(1, 0, c)], R_, "red")
		k.face([I(1, 0, c), I(1, 0, c + 1), I(2, 0, c + 1), I(2, 0, c)], M_, "fluo_red")
		# back (+Y): plain red plastic
		k.face([I(0, 1, c), I(1, 1, c), I(1, 1, c + 1), I(0, 1, c + 1)], P_, "red")
		k.face([I(1, 1, c), I(2, 1, c), I(2, 1, c + 1), I(1, 1, c + 1)], P_, "red")
		# rims
		k.face([I(0, 0, c), I(0, 1, c), I(0, 1, c + 1), I(0, 0, c + 1)], P_, "red")
		k.face([I(2, 0, c), I(2, 0, c + 1), I(2, 1, c + 1), I(2, 1, c)], P_, "red")
	# stand: a wire bar across under the triangle, two feet, two brackets
	for sx in (-1, 1):
		k.box((sx * 0.17, 0.02, 0.006), (0.035, 0.20, 0.012), M_, "black")
		k.box((sx * 0.15, 0.027, 0.045), (0.010, 0.010, 0.07), ME, "steel")
	k.box((0, 0.02, 0.016), (0.36, 0.010, 0.008), ME, "steel")
	return k, dict(size_note="45 cm side, stands ~0.47 m high", origin="base centre on the ground")


def evidence_marker():
	"""A-frame tent marker. Every UV lies in atlas cell '1'; the game shows number n
	by offsetting the UVs by the cell (see props.json -> atlas)."""
	k = pk.Kit()
	W, slant, ang = 0.10, 0.08, math.radians(22)
	H = slant * math.cos(ang)
	d = slant * math.sin(ang)
	rg = 0.003
	prof = [(-d, 0.0), (-rg, H), (rg, H), (d, 0.0)]      # (y, z), front panel at -y
	xs = (-W / 2, W / 2)

	def P(x, i):
		return Vector((x, prof[i][0], prof[i][1]))

	def uv(cu, cv):      # cell units (Godot: v down) inside cell 1 -> Blender UV
		return (cu / 3.0, 1.0 - cv / 3.0)
	Y = uv(0.5, 0.97)    # plain yellow spot (bottom margin of the cell)
	b = len(k.v)
	for x in xs:
		for i in range(4):
			k.v.append(P(x, i))

	def I(xi, i):
		return b + xi * 4 + i
	u0, u1, v0, v1 = 0.05, 0.95, 0.14, 0.86
	# front panel (faces -Y): x left->right = u0->u1, top (ridge) v0, bottom v1
	k.face([I(0, 0), I(1, 0), I(1, 1), I(0, 1)], EV, "yellow", uvs=[uv(u0, v1), uv(u1, v1), uv(u1, v0), uv(u0, v0)])
	# back panel (faces +Y): seen from behind, +x is on the left
	k.face([I(1, 3), I(0, 3), I(0, 2), I(1, 2)], EV, "yellow", uvs=[uv(u0, v1), uv(u1, v1), uv(u1, v0), uv(u0, v0)])
	k.face([I(0, 1), I(1, 1), I(1, 2), I(0, 2)], EV, "yellow", uvs=[Y] * 4)     # ridge
	k.face([I(0, 0), I(0, 3), I(1, 3), I(1, 0)], EV, "yellow", uvs=[Y] * 4)     # bottom
	k.face([I(0, 3), I(0, 0), I(0, 1), I(0, 2)], EV, "yellow", uvs=[Y] * 4)     # -x end
	k.face([I(1, 0), I(1, 3), I(1, 2), I(1, 1)], EV, "yellow", uvs=[Y] * 4)     # +x end
	return k, dict(size_note="10 cm wide, 8 cm panels, 7.4 cm high", origin="base centre on the ground")


def barrier_post():
	k = pk.Kit()
	k.lathe([(0.16, 0.0), (0.16, 0.03), (0.125, 0.058), (0.03, 0.072)], 10, (M_, "rubber"), cap0=True, cap1=True)
	zs = [0.065, 0.23, 0.39, 0.55, 0.71, 0.87]
	prof = [(0.022, z) for z in zs]
	parts = [(R_, "white" if i % 2 == 0 else "red") for i in range(len(zs) - 1)]
	k.lathe(prof, 6, parts, cap0=False, cap1=False, phase=math.pi / 6)
	# tape cassette head
	k.lathe([(0.038, 0.865), (0.038, 0.965), (0.026, 0.99), (0.0, 0.998)], 8, [(P_, "red"), (P_, "red"), (P_, "red")],
		cap0=True, cap1=False, phase=math.pi / 8)
	return k, dict(size_note="1.0 m high, base 32 cm diameter", origin="base centre on the ground",
		tape_anchor_blender=[0.0, 0.0, 0.93])


def barrier_tape():
	"""1 m straight tape from x = 0 (origin, the anchor point) to x = 1, centre line at
	z = 0; 5 cm high, red / white 45-degree stripes, both sides."""
	k = pk.Kit()
	L, h, sw = 1.0, 0.05, 0.10
	n = int(L / sw) + 2

	def clip(poly, x0, x1):
		out = poly
		for lim, keep in ((x0, lambda p: p[0] >= x0), (x1, lambda p: p[0] <= x1)):
			res = []
			for i in range(len(out)):
				a, b = out[i], out[(i + 1) % len(out)]
				ka, kb = keep(a), keep(b)
				if ka:
					res.append(a)
				if ka != kb:
					t = (lim - a[0]) / (b[0] - a[0])
					res.append((lim, a[1] + t * (b[1] - a[1])))
			out = res
		return out
	for i in range(-1, n):
		xa = i * sw
		poly = [(xa, -h / 2), (xa + sw, -h / 2), (xa + sw + h, h / 2), (xa + h, h / 2)]
		poly = clip(poly, 0.0, L)
		if len(poly) < 3:
			continue
		col = "red" if i % 2 == 0 else "white"
		k.poly([(x, -0.0005, z) for x, z in poly], R_, col)                       # front (-Y)
		k.poly([(x, 0.0005, z) for x, z in reversed(poly)], R_, col)              # back (+Y)
	return k, dict(size_note="1 m x 5 cm, scale along X", origin="one end (x = 0) at the tape's centre line")


def radar_gun():
	"""Hand-held speed radar, pistol grip. Built with the muzzle at -Y."""
	k = pk.Kit()
	bw, bl, bh = 0.066, 0.20, 0.080
	bz = 0.105
	# body
	k.box((0, 0.0, bz + bh / 2), (bw, bl, bh), P_, "dark_grey")
	# top ridge / sight
	k.box((0, 0.02, bz + bh + 0.006), (0.022, 0.10, 0.012), P_, "dark_grey", skip=("-z",))
	# antenna horn + lens at the front
	Mh = Matrix.Translation((0, -bl / 2, bz + bh / 2)) @ Matrix.Rotation(math.pi / 2, 4, "X")
	k.lathe([(0.036, 0.0), (0.043, 0.035), (0.043, 0.045), (0.0, 0.047)], 10,
		[(P_, "dark_grey"), (P_, "black"), (G_, "lens")], M=Mh, cap0=False, cap1=False, phase=math.pi / 10)
	# rear display panel + 3 buttons
	k.box((0, bl / 2 + 0.0015, bz + bh * 0.62), (0.046, 0.003, 0.028), G_, "display", skip=("-y",))
	for i, x in enumerate((-0.015, 0.0, 0.015)):
		k.box((x, bl / 2 + 0.002, bz + 0.016), (0.009, 0.004, 0.008), M_, "button" if i == 1 else "black",
			skip=("-y",))
	# pistol grip, raked back 15 degrees
	gh, rake = 0.115, math.radians(15)
	gy, gz = 0.045, bz + 0.004
	back = gh * math.tan(rake)
	k.prism([(gy - 0.023, gz), (gy + 0.023, gz), (gy + 0.023 + back, gz - gh), (gy - 0.023 + back, gz - gh)],
		-0.017, 0.017, "x", M_, "rubber")    # raked sides, flat foot
	# trigger + guard
	k.box((0, -0.004, bz - 0.018), (0.010, 0.010, 0.030), M_, "black")
	k.box((0, -0.010, bz - 0.038), (0.012, 0.046, 0.006), P_, "dark_grey")
	# recentre: base centre on the ground
	lo, hi = k.bbox()
	k.transform(Matrix.Translation((-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -lo[2])))
	off = Vector((-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -lo[2]))
	# grip point: middle of the handle, on its axis (own frame after recentring)
	hand_pt = Vector((0, gy + back * 0.05 / gh, gz - 0.05)) + off
	return k, dict(size_note="25 cm long, 7 cm wide, 21 cm high", origin="base centre (grip foot) on the ground",
		hand_pt=hand_pt)


# ---------------------------------------------------------------------------
# Street details (origin at the base centre, on the ground, front -Y)
# ---------------------------------------------------------------------------
def bench():
	k = pk.Kit()
	leg = [(-0.25, 0.0), (0.29, 0.0), (0.29, 0.05), (0.19, 0.09), (0.17, 0.40), (0.29, 0.84), (0.23, 0.86),
		(0.11, 0.405), (-0.21, 0.405), (-0.25, 0.37)]
	for sx in (-1, 1):
		k.prism(leg, sx * 0.68 - 0.06, sx * 0.68 + 0.06, "x", M_, "concrete")
	L = 1.80
	for i in range(4):     # seat slats
		y = -0.24 + i * 0.105
		k.box((0, y, 0.425), (L, 0.09, 0.035), M_, "wood", sws={"-x": "wood_dark", "+x": "wood_dark"})
	p0, p1 = Vector((0, 0.11, 0.405)), Vector((0, 0.23, 0.86))     # back support's front edge
	dv = (p1 - p0).normalized()
	nv = Vector((0, -dv.z, dv.y))                                   # its forward normal
	ang = math.atan2(dv.z, dv.y)
	for i in range(3):     # back slats lying on that edge
		p = p0 + (0.14 + i * 0.12) * dv + 0.0125 * nv
		Mb = Matrix.Translation(p) @ Matrix.Rotation(ang - math.pi / 2, 4, "X")
		k.box((0, 0, 0), (L, 0.025, 0.09), M_, "wood", M=Mb, sws={"-x": "wood_dark", "+x": "wood_dark"})
	return k, dict(size_note="1.8 m long, 0.55 m deep, 0.86 m high", origin="base centre on the ground")


def litter_bin():
	k = pk.Kit()
	prof = [(0.17, 0.0), (0.17, 0.05), (0.20, 0.07), (0.20, 0.16), (0.205, 0.17), (0.205, 0.22), (0.20, 0.23),
		(0.20, 0.58), (0.205, 0.59), (0.205, 0.64), (0.215, 0.66), (0.215, 0.69), (0.19, 0.70), (0.19, 0.34),
		(0.0, 0.34)]
	parts = [(P_, "rim_metal"), (P_, "rim_metal"), (P_, "paint_green"), (P_, "paint_green"), (P_, "gold"),
		(P_, "paint_green"), (P_, "paint_green"), (P_, "paint_green"), (P_, "gold"), (P_, "paint_green_dark"),
		(P_, "paint_green_dark"), (P_, "paint_green_dark"), (M_, "black"), (M_, "black")]
	k.lathe(prof, 14, parts, cap0=True, cap1=False)
	return k, dict(size_note="0.70 m high, 0.43 m diameter", origin="base centre on the ground")


def kiosk():
	k = pk.Kit()
	W, D, H = 2.0, 1.5, 2.4
	hw, hd = W / 2, D / 2
	zb, zt = 0.12, 2.15
	k.box((0, 0, zb / 2), (W + 0.04, D + 0.04, zb), M_, "concrete_dark")
	# walls: back + sides full; front = frame around the window
	k.box((0, 0.05, (zb + zt) / 2), (W, D - 0.10, zt - zb), P_, "kiosk_white", skip=("-y", "-z", "+z"),
		sws={"+x": "kiosk_white", "-x": "kiosk_white"})
	wz0, wz1, wx = 0.95, 1.95, 0.78
	fy = -hd + 0.05
	k.box((0, fy, (zb + wz0) / 2), (W, 0.10, wz0 - zb), P_, "kiosk_blue", skip=("+y", "-z"))
	k.box((0, fy, (wz1 + zt) / 2), (W, 0.10, zt - wz1), P_, "kiosk_white", skip=("+y", "+z"))
	for sx in (-1, 1):
		k.box((sx * (wx + hw) / 2, fy, (wz0 + wz1) / 2), (hw - wx, 0.10, wz1 - wz0), P_, "kiosk_white",
			skip=("+y", "-z", "+z"))
	# window: dark glass a little recessed, a mullion, the inner reveal
	k.box((0, fy + 0.03, (wz0 + wz1) / 2), (2 * wx, 0.01, wz1 - wz0), G_, "glass", skip=("+y",))
	k.box((0, fy, (wz0 + wz1) / 2), (0.04, 0.06, wz1 - wz0), P_, "kiosk_white", skip=("+y",))
	k.box((0, fy - 0.01, wz1 - 0.02), (2 * wx, 0.04, 0.04), P_, "kiosk_white", skip=("+y",))
	# counter shelf
	k.box((0, -hd - 0.11, wz0 + 0.02), (1.7, 0.26, 0.04), P_, "kiosk_white")
	for sx in (-1, 1):
		k.prism([(-hd - 0.02, wz0 - 0.18), (-hd - 0.02, wz0), (-hd - 0.2, wz0)], sx * 0.7 - 0.01, sx * 0.7 + 0.01,
			"x", ME, "steel")
	# roll shutter: housing over the window + the shutter half down, with ribs
	k.box((0, fy - 0.07, wz1 + 0.07), (2 * wx + 0.08, 0.14, 0.14), P_, "shutter")
	sh0 = 1.62
	k.box((0, fy - 0.03, (sh0 + wz1) / 2), (2 * wx, 0.012, wz1 - sh0), ME, "shutter", skip=("+y",))
	for i in range(5):
		z = sh0 + 0.03 + i * (wz1 - sh0 - 0.04) / 4.5
		k.box((0, fy - 0.038, z), (2 * wx, 0.006, 0.012), ME, "mid_grey", skip=("+y",))
	k.box((0, fy - 0.04, sh0 + 0.01), (2 * wx, 0.02, 0.025), ME, "dark_grey")
	# blank fascia band + roof slab
	k.box((0, 0, 2.25), (W + 0.10, D + 0.10, 0.20), P_, "kiosk_blue", sws={"-z": "kiosk_white"})
	k.box((0, 0, 2.25), (W + 0.104, D + 0.104, 0.03), P_, "kiosk_white", skip=("-z", "+z"))
	k.box((0, 0, 2.375), (W + 0.24, D + 0.24, 0.05), M_, "light_grey")
	# door on the +X side
	k.box((hw + 0.01, 0.25, zb + 0.95), (0.02, 0.85, 1.9), P_, "kiosk_blue", skip=("-x",))
	k.box((hw + 0.03, -0.1, zb + 0.95), (0.03, 0.03, 0.14), ME, "steel", skip=("-x",))
	# air conditioner on the -X side
	k.box((-hw - 0.13, 0.2, 1.75), (0.25, 0.75, 0.50), P_, "kiosk_white", skip=("+x",))
	k.box((-hw - 0.256, 0.2, 1.75), (0.002, 0.55, 0.36), M_, "mid_grey", skip=("+x",))
	k.lathe([(0.15, 0.0), (0.15, 0.003)], 12, (M_, "dark_grey"), cap0=False, cap1=True,
		M=Matrix.Translation((-hw - 0.258, 0.2, 1.75)) @ Matrix.Rotation(-math.pi / 2, 4, "Y"))
	# awning over the counter (two colour bands)
	for i, col in enumerate(("awning_red", "kiosk_white", "awning_red")):
		Ma = Matrix.Translation((-0.6 + i * 0.6, -hd - 0.30, 2.12)) @ Matrix.Rotation(math.radians(18), 4, "X")
		k.box((0, 0, 0), (0.6, 0.62, 0.02), M_, col, M=Ma, skip=(("-x",) if i else ()) + (("+x",) if i < 2 else ()))
	return k, dict(size_note="2.0 x 1.5 x 2.4 m (awning 0.6 m in front)", origin="base centre on the ground")


def planter():
	k = pk.Kit()
	W, D, H, wall, sink = 1.2, 0.6, 0.45, 0.07, 0.05
	hw, hd = W / 2, D / 2
	iw, idp = hw - wall, hd - wall
	k.box((0, 0, H / 2), (W, D, H), M_, "concrete", skip=("+z",))
	k.box((0, 0, 0.03), (W + 0.04, D + 0.04, 0.06), M_, "concrete_dark", skip=("-z", "+z"))
	b = len(k.v)
	o = [(-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd)]
	ii = [(-iw, -idp), (iw, -idp), (iw, idp), (-iw, idp)]
	for x, y in o:
		k.v.append(Vector((x, y, H)))
	for x, y in ii:
		k.v.append(Vector((x, y, H)))
	for x, y in ii:
		k.v.append(Vector((x, y, H - sink)))
	for c in range(4):
		n = (c + 1) % 4
		k.face([b + c, b + n, b + 4 + n, b + 4 + c], M_, "concrete")             # rim
		k.face([b + 4 + c, b + 4 + n, b + 8 + n, b + 8 + c], M_, "concrete_dark")  # inner wall
	k.face([b + 8, b + 9, b + 10, b + 11], M_, "soil")
	# low shrub: lumps of leaves
	for i, (x, y, s, sw) in enumerate(((-0.36, 0.02, 0.19, "leaf"), (-0.12, -0.05, 0.21, "leaf_dark"),
			(0.12, 0.04, 0.20, "leaf"), (0.36, -0.02, 0.18, "leaf_dark"), (0.0, 0.10, 0.15, "leaf"))):
		k.blob((x, y, H - 0.02 + 0.55 * s), (s, s * 0.85, s * 0.62), M_, sw, seed=i + 1)
	return k, dict(size_note="1.2 x 0.6 x 0.45 m box, shrub to ~0.9 m", origin="base centre on the ground")


def _fence_post(k, x):
	k.box((x, 0, 0.36), (0.05, 0.05, 0.72), P_, "paint_green_dark", skip=("+z",))
	k.mesh([(x - 0.03, -0.03, 0.72), (x + 0.03, -0.03, 0.72), (x + 0.03, 0.03, 0.72), (x - 0.03, 0.03, 0.72),
		(x, 0, 0.79)], [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (3, 2, 1, 0)], P_, "gold")


def fence_section():
	"""2 m low sidewalk fence along +X; the post at x = 0 belongs to this section,
	the run is closed by one fence_post at its far end."""
	k = pk.Kit()
	_fence_post(k, 0.0)
	L = 2.0
	for z in (0.12, 0.60):
		k.box(((0.025 + L - 0.025) / 2, 0, z), (L - 0.05, 0.03, 0.025), P_, "paint_green_dark")
	n = 17
	for i in range(n):
		x = 0.025 + (i + 0.5) * (L - 0.05) / n
		top = 0.66 if i % 2 == 0 else 0.62
		k.box((x, 0, (0.12 + top) / 2), (0.014, 0.014, top - 0.12), P_, "paint_green", skip=("-z", "+z"))
		k.mesh([(x - 0.007, -0.007, top), (x + 0.007, -0.007, top), (x + 0.007, 0.007, top), (x - 0.007, 0.007, top),
			(x, 0, top + 0.035)], [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], P_, "gold")
	# a gentle arch in the middle band (a classic Tashkent park fence touch)
	m = 8
	for j in range(m):
		a0, a1 = j / m, (j + 1) / m
		x0, x1 = 0.10 + a0 * (L - 0.20), 0.10 + a1 * (L - 0.20)
		z0 = 0.30 + 0.10 * math.sin(math.pi * a0)
		z1 = 0.30 + 0.10 * math.sin(math.pi * a1)
		Ma = Matrix.Translation(((x0 + x1) / 2, 0, (z0 + z1) / 2)) @ Matrix.Rotation(-math.atan2(z1 - z0, x1 - x0), 4, "Y")
		k.box((0, 0, 0), (math.hypot(x1 - x0, z1 - z0) + 0.004, 0.012, 0.014), P_, "paint_green", M=Ma,
			skip=("-x", "+x"))
	return k, dict(size_note="2.0 m long, 0.66 m (post 0.79 m) high",
		origin="one end: the post's base centre at x = 0; the section runs along +X")


def fence_post():
	k = pk.Kit()
	_fence_post(k, 0.0)
	return k, dict(size_note="0.05 x 0.05 x 0.79 m", origin="base centre on the ground")


def bollard():
	k = pk.Kit()
	prof = [(0.105, 0.0), (0.105, 0.035), (0.08, 0.07), (0.068, 0.11), (0.062, 0.60), (0.062, 0.66), (0.07, 0.675),
		(0.07, 0.71), (0.06, 0.725), (0.055, 0.80), (0.035, 0.86), (0.0, 0.88)]
	parts = [(P_, "dark_grey")] * 4 + [(R_, "white")] + [(P_, "dark_grey")] * 2 + [(P_, "gold")] + \
		[(P_, "dark_grey")] * 3
	k.lathe(prof, 10, parts, cap0=True, cap1=False)
	return k, dict(size_note="0.88 m high, 21 cm base", origin="base centre on the ground")


# ---------------------------------------------------------------------------
# evidence numbers atlas (3 x 3 cells, 128 px each, digits 1..9)
# ---------------------------------------------------------------------------
def _arc(cx, cy, rx, ry, a0, a1, n=14):
	return [(cx + rx * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
		cy + ry * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def _digit_strokes(d):
	"""Polylines of a plain sans digit in a 0.62 x 1.0 box (y up)."""
	if d == 1:
		return [[(0.14, 0.80), (0.38, 1.0), (0.38, 0.0)], [(0.10, 0.0), (0.62, 0.0)]]
	if d == 2:
		return [_arc(0.31, 0.71, 0.28, 0.29, 165, -35) + [(0.0, 0.0), (0.62, 0.0)]]
	if d == 3:
		return [_arc(0.30, 0.76, 0.26, 0.24, 155, -90), _arc(0.30, 0.27, 0.30, 0.27, 90, -155)]
	if d == 4:
		return [[(0.47, 0.0), (0.47, 1.0), (0.0, 0.30), (0.62, 0.30)]]
	if d == 5:
		return [[(0.58, 1.0), (0.10, 1.0), (0.06, 0.55)] + _arc(0.31, 0.32, 0.30, 0.33, 135, -150)]
	if d == 6:
		return [_arc(0.33, 0.52, 0.30, 0.48, 55, 200), _arc(0.32, 0.30, 0.29, 0.30, 0, 360, 24)]
	if d == 7:
		return [[(0.0, 1.0), (0.62, 1.0), (0.20, 0.0)]]
	if d == 8:
		return [_arc(0.31, 0.76, 0.25, 0.23, 0, 360, 24), _arc(0.31, 0.27, 0.30, 0.27, 0, 360, 24)]
	if d == 9:
		return [[(0.62 - x, 1.0 - y) for x, y in s] for s in _digit_strokes(6)]


def evidence_atlas(path):
	C = 128
	img = np.zeros((3 * C, 3 * C, 4), np.float32)
	img[:, :, :3] = pk.SWATCHES[pk.SW["yellow"]][1]
	img[:, :, 3] = 1.0
	yy, xx = np.mgrid[0:C, 0:C].astype(np.float32) + 0.5
	scale = C * 0.56           # digit height in px
	hw = 0.075                 # stroke half width (digit units)
	for n in range(1, 10):
		col, row = (n - 1) % 3, (n - 1) // 3
		# digit box centred in the cell (top-down image coords)
		ox, oy = C / 2 - 0.31 * scale, C / 2 + 0.5 * scale
		px = (xx - ox) / scale
		py = (oy - yy) / scale
		dist = np.full((C, C), 9.0, np.float32)
		for s in _digit_strokes(n):
			for (x0, y0), (x1, y1) in zip(s[:-1], s[1:]):
				dx, dy = x1 - x0, y1 - y0
				ll = dx * dx + dy * dy or 1e-9
				t = np.clip(((px - x0) * dx + (py - y0) * dy) / ll, 0, 1)
				dist = np.minimum(dist, np.hypot(px - x0 - t * dx, py - y0 - t * dy))
		a = np.clip(0.5 - (dist - hw) * scale, 0, 1)[..., None]
		cell = img[row * C:(row + 1) * C, col * C:(col + 1) * C, :3]
		img[row * C:(row + 1) * C, col * C:(col + 1) * C, :3] = cell * (1 - a) + np.array([0.03, 0.03, 0.03]) * a
	return pk.save_image(img[::-1].copy(), path, "evidence_numbers")


# ---------------------------------------------------------------------------
PROPS = [
	# id, builder, kind, tri budget
	("baton", baton, "hand", 300), ("phone", phone, "hand", 300), ("papers", papers, "hand", 300),
	("tablet", tablet, "hand", 300),
	("cone", cone, "road", 400), ("warning_triangle", warning_triangle, "road", 200),
	("evidence_marker", evidence_marker, "road", 100), ("barrier_post", barrier_post, "road", 200),
	("barrier_tape", barrier_tape, "road", 200), ("radar_gun", radar_gun, "road+hand", 400),
	("bench", bench, "street", 800), ("bin", litter_bin, "street", 800), ("kiosk", kiosk, "street", 1500),
	("planter", planter, "street", 800), ("fence_section", fence_section, "street", 800),
	("fence_post", fence_post, "street", 100), ("bollard", bollard, "street", 800),
]

# radar gun in the right hand: muzzle (-Y own) along the fingers (+Y bone),
# top (+Z own) towards the thumb (-X bone), so own +X -> bone -Z (into the palm side)
RADAR_ROT = ((0, 0, -1), (0, -1, 0), (-1, 0, 0))
RADAR_PALM = Vector((0.0, 0.06, -0.056))   # where the handle's middle sits in the hand frame


def main():
	only = None
	if "--" in sys.argv:
		a = sys.argv[sys.argv.index("--") + 1:]
		if "--only" in a:
			only = set(a[a.index("--only") + 1].split(","))
	bpy.ops.wm.read_factory_settings(use_empty=True)
	os.makedirs(OUT, exist_ok=True)
	pal = pk.save_image(pk.palette_pixels(), os.path.join(OUT, "props_palette.png"), "props_palette")
	atlas = evidence_atlas(os.path.join(OUT, "evidence_numbers.png"))
	mats = pk.make_materials(pal, {"evidence_marker": (atlas, 0.6, 0.0)})
	jpath = os.path.join(OUT, "props.json")
	old = json.load(open(jpath)) if os.path.exists(jpath) else {}
	db = {
		"_about": "Procedural props (pipeline/props/make_props.py). Sizes in metres, Blender axes in the builder "
			"(Z up, front -Y) = glTF / Godot (Y up, front +Z). size_m = [x, y, z] extent of the prop in its own "
			"frame (x = width, y = depth / length, z = height, Blender axes).",
		"_palette": {"file": "props_palette.png", "cells": pk.PAL_N, "px": pk.PAL_PX,
			"swatches": [n for n, _ in pk.SWATCHES]},
		"_materials": {**{n: {"roughness": r, "metallic": m} for n, (r, m) in pk.MATERIALS.items()},
			"evidence_marker": {"roughness": 0.6, "metallic": 0.0, "texture": "evidence_numbers.png"}},
		"_hand_props": "mesh_space 'skeleton_rest': vertices are in the shared skeleton's rest space "
			"(assets-src/people/skeleton.json), already where the hand holds them. Skin every vertex to `bone` with "
			"weight 1 and the skeleton's inverse bind (or: put the mesh under a BoneAttachment3D(bone) with "
			"transform = bone_rest.affine_inverse()). `grip` = the prop's own frame in the bone's rest frame "
			"(bone-local axes are the same in Blender and glTF/Godot: +Y to the fingertips, -Z palm normal), so "
			"vertex_rest = bone_rest @ grip @ vertex_own. `bone_rest` is given in glTF/Godot space (Y up). "
			"Matrices are row-major 4x4. mesh_space 'own' (radar_gun): the GLB is in its own frame; in Godot put it "
			"under BoneAttachment3D(bone) with transform = grip_godot (= grip @ Y-up^-1, since the GLB's own axes "
			"are glTF's).",
		"props": {},
	}
	if only and "props" in old:
		db["props"] = old["props"]
	for pid, fn, kind, budget in PROPS:
		if only and pid not in only:
			continue
		k, info = fn()
		lo, hi = k.bbox()
		ent = {"file": pid + ".glb", "kind": kind, "size_m": [round(float(hi[i] - lo[i]), 4) for i in range(3)],
			"size_note": info["size_note"], "tri_budget": budget}
		if kind == "hand":
			g = GRIPS[pid]
			G = grip_matrix(g["t"], eul=g["eul"])
			B = bone_rest(g["bone"])
			k.transform(B @ G)
			ent.update(mesh_space="skeleton_rest", bone=g["bone"], grip=pk.rows(G), bone_rest=pk.rows(pk.Y_UP @ B),
				origin="own frame: " + {"baton": "handle end, +Y to the tip",
					"phone": "centre, long axis +Y, screen -Z",
					"papers": "booklet's bottom centre, long axis +Y, stack +Z",
					"tablet": "centre, long axis +Y, screen -Z"}[pid] + "; GLB = skeleton rest space")
		else:
			ent.update(mesh_space="own", origin=info["origin"])
		if pid == "radar_gun":
			R = Matrix(RADAR_ROT).to_4x4()
			G = Matrix.Translation(RADAR_PALM - (R @ info["hand_pt"])) @ R
			ent.update(bone="RightHand", grip=pk.rows(G), grip_godot=pk.rows(G @ pk.Y_UP.inverted()),
				bone_rest=pk.rows(pk.Y_UP @ bone_rest("RightHand")),
				hand_note="muzzle along the fingers, top towards the thumb, handle across the palm")
		if pid == "barrier_post":
			t = info["tape_anchor_blender"]
			ent["tape_anchor"] = {"blender": t, "godot": [t[0], t[2], -t[1] + 0.0],
				"note": "put barrier_tape's origin here and point its +X at the next post's anchor; scale X = distance"}
		if pid == "barrier_tape":
			ent["scale_axis"] = "x"
			ent["note"] = "stripes stretch with the scale; past ~2 m use several segments"
		if pid == "fence_section":
			ent["chain"] = {"step_m": 2.0, "axis": "x", "end_post": "fence_post"}
		if pid == "evidence_marker":
			ent["atlas"] = {"file": "evidence_numbers.png", "cols": 3, "rows": 3, "cell_px": 128,
				"mesh_cell": 1, "layout": "number n in cell col = (n-1) % 3, row = (n-1) // 3, row 0 at the image top",
				"uv_offset_godot": "Vector2(((n-1) % 3) / 3.0, ((n-1) / 3) / 3.0) added to the mesh UVs "
					"(uv1_offset of the material; Godot UV origin = image top-left)"}
		ob = k.build(pid, mats)
		ent["tris"] = pk.tri_count(ob)
		ent["materials"] = [m.name for m in ob.data.materials]
		pk.export_glb(ob, os.path.join(OUT, pid + ".glb"))
		db["props"][pid] = ent
		print("PROP %-17s tris %4d / %4d size %s" % (pid, ent["tris"], budget, ent["size_m"]))
		if ent["tris"] > budget:
			print("  OVER BUDGET", pid)
	with open(jpath, "w", newline="\n") as f:
		json.dump(db, f, indent=1)
		f.write("\n")
	print("wrote", jpath)


main()
