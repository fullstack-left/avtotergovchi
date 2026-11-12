# Shared math for make_anims.py (runs inside Blender: uses mathutils).
#
# A pose is described in "rest armature axes" (Blender, Z up, the person
# faces -Y, their left hand at +X):
#   G[b]  = global rotation of bone b relative to its rest orientation
#           (posed orientation = G[b] @ Rest[b]),
#   J[b]  = G[parent]^-1 @ G[b]  (joint rotation, expressed in rest axes),
#   local pose quaternion Q[b] = Rest[b]^-1 @ J[b] @ Rest[b].
# Because every body keeps the template's rest orientations, Q is the same
# on every body.
#
# Sign conventions (rest axes):
#   Rx(+a): an up-pointing segment tilts forward (trunk flexion);
#           a down-pointing one swings backward (knee flexion);
#           hip / shoulder flexion is Rx(-a).
#   Rz(+a): turn to the person's left.  Ry(+a): up tilts to the left.
import math
from mathutils import Vector, Quaternion, Matrix

FPS = 30
BONES = ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head",
	"LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
	"RightShoulder", "RightArm", "RightForeArm", "RightHand",
	"LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase",
	"RightUpLeg", "RightLeg", "RightFoot", "RightToeBase"]
PARENT = {"Hips": None, "Spine": "Hips", "Spine1": "Spine", "Spine2": "Spine1", "Neck": "Spine2", "Head": "Neck",
	"LeftShoulder": "Spine2", "LeftArm": "LeftShoulder", "LeftForeArm": "LeftArm", "LeftHand": "LeftForeArm",
	"RightShoulder": "Spine2", "RightArm": "RightShoulder", "RightForeArm": "RightArm", "RightHand": "RightForeArm",
	"LeftUpLeg": "Hips", "LeftLeg": "LeftUpLeg", "LeftFoot": "LeftLeg", "LeftToeBase": "LeftFoot",
	"RightUpLeg": "Hips", "RightLeg": "RightUpLeg", "RightFoot": "RightLeg", "RightToeBase": "RightFoot"}
SIDES = (("L", "Left", 1.0), ("R", "Right", -1.0))

X = Vector((1.0, 0.0, 0.0))
Y = Vector((0.0, 1.0, 0.0))
Z = Vector((0.0, 0.0, 1.0))
FWD = Vector((0.0, -1.0, 0.0))
KNEE_MIN = 2.0    # deg: knees never straighter than this (no hyperextension)
ELBOW_MIN = 4.0


def rad(d):
	return d * math.pi / 180.0


def deg(r):
	return r * 180.0 / math.pi


def qa(axis, d):
	return Quaternion(Vector(axis).normalized(), rad(d))


def Rx(d):
	return qa(X, d)


def Ry(d):
	return qa(Y, d)


def Rz(d):
	return qa(Z, d)


def ypr(yaw=0.0, pitch=0.0, roll=0.0):
	"""World rotation: yaw (left +) about Z, pitch (forward lean +), roll (lean left +)."""
	return Rz(yaw) @ Rx(pitch) @ Ry(roll)


def short(q):
	return q if q.w >= 0.0 else -q


def qpow(q, w):
	return Quaternion().slerp(short(q), w)


def twist_about(q, axis):
	"""Twist part of q about axis (swing-twist decomposition)."""
	q = short(q)
	v = Vector((q.x, q.y, q.z))
	p = axis * v.dot(axis)
	t = Quaternion((q.w, p.x, p.y, p.z))
	if t.magnitude < 1e-9:
		return Quaternion()
	t.normalize()
	return t


def frame_rot(d0, n0, d1, n1):
	"""Rotation taking the orthonormal frame (d0, n0) to (d1, n1)."""
	def fr(d, n):
		d = d.normalized()
		n = (n - n.dot(d) * d).normalized()
		return Matrix((d, n, d.cross(n))).transposed()
	return (fr(d1, n1) @ fr(d0, n0).transposed()).to_quaternion()


# ---------------------------------------------------------------- curves
def smooth(x):
	"""C2 smootherstep on [0,1]."""
	x = min(1.0, max(0.0, x))
	return x * x * x * (x * (6.0 * x - 15.0) + 10.0)


def smoothstep3(x):
	x = min(1.0, max(0.0, x))
	return x * x * (3.0 - 2.0 * x)


def hermite(p0, m0, p1, m1, s, dt):
	s2, s3 = s * s, s * s * s
	return ((2 * s3 - 3 * s2 + 1) * p0 + (s3 - 2 * s2 + s) * dt * m0
		+ (-2 * s3 + 3 * s2) * p1 + (s3 - s2) * dt * m1)


def periodic_hermite(knots, p):
	"""knots: [(phase, value, slope_per_phase)], phases in [0,1), sorted."""
	p = p % 1.0
	n = len(knots)
	for i in range(n):
		a = knots[i]
		b = knots[(i + 1) % n]
		pa, pb = a[0], b[0] + (1.0 if i == n - 1 else 0.0)
		q = p if p >= pa else p + 1.0
		if pa <= q <= pb:
			dt = pb - pa
			return hermite(a[1], a[2], b[1], b[2], (q - pa) / dt, dt)
	raise ValueError("phase outside knots")


def harm(t, L, terms):
	"""Loop-safe sum of sines: terms = [(k, amp, phase_cycles)], k integer."""
	return sum(a * math.sin(2.0 * math.pi * (k * t / L + ph)) for k, a, ph in terms)


def seq(t, keys):
	"""Key-pose sequence with smootherstep easing (zero velocity at keys).
	keys: [(time, value)] with value a float or a tuple of floats."""
	if t <= keys[0][0]:
		return keys[0][1]
	for (t0, v0), (t1, v1) in zip(keys, keys[1:]):
		if t <= t1:
			s = smooth((t - t0) / (t1 - t0)) if t1 > t0 else 1.0
			if isinstance(v0, (tuple, list)):
				return tuple(a + (b - a) * s for a, b in zip(v0, v1))
			return v0 + (v1 - v0) * s
	return keys[-1][1]


def lerp_t(a, b, s):
	return tuple(x + (y - x) * s for x, y in zip(a, b))


def softmin(a, b, k):
	m = min(a, b)
	return m - k * math.log(math.exp(-(a - m) / k) + math.exp(-(b - m) / k))


# ---------------------------------------------------------------- rig
class Chain:
	"""Two-bone chain root->mid->end with a hinge at mid (knee / elbow).
	All vectors in rest axes relative to the root bone's parent."""

	def __init__(self, rig, a, b, c, hinge, sign, min_flex):
		h = rig.h
		u = h[b] - h[a]
		w = h[c] - h[b]
		self.L1, self.L2 = u.length, w.length
		self.u0, self.w0 = u / self.L1, w / self.L2
		hv = Vector(hinge)
		self.a0 = (hv - hv.dot(self.w0) * self.w0).normalized()
		self.s = sign
		self.rest_flex = self.flex_of(self.u0, self.w0, self.a0)
		self.th_min = rad(min_flex) - self.rest_flex
		self.th_max = rad(160.0) - self.rest_flex
		p = self.p(rad(40.0))
		ph = p.normalized()
		e = self.L1 * self.u0
		n = (e - e.dot(ph) * ph).normalized()
		a0p = (self.a0 - self.a0.dot(ph) * ph).normalized()
		self.sig = 1.0 if n.cross(ph).dot(a0p) > 0 else -1.0

	def rot(self, th):
		return Quaternion(self.a0, self.s * th)

	def p(self, th):
		return self.L1 * self.u0 + self.rot(th) @ (self.L2 * self.w0)

	def flex_of(self, u, w, a):
		up = u - u.dot(a) * a
		wp = w - w.dot(a) * a
		return self.s * math.atan2(up.cross(wp).dot(a), up.dot(wp))

	def reach(self, flex_deg):
		return self.p(rad(flex_deg) - self.rest_flex).length

	def solve(self, Gp, root, target, pole):
		dv = target - root
		d = dv.length
		lo, hi = self.th_min, self.th_max
		dmax, dmin = self.p(lo).length, self.p(hi).length
		miss = 0.0
		if d >= dmax:
			th, miss = lo, d - dmax
		elif d <= dmin:
			th, miss = hi, dmin - d
		else:
			for _ in range(48):
				mid = 0.5 * (lo + hi)
				if self.p(mid).length > d:
					lo = mid
				else:
					hi = mid
			th = 0.5 * (lo + hi)
		pw = Gp @ self.p(th)
		ph = pw.normalized()
		a0w = Gp @ self.a0
		t = dv.normalized()
		P = pole - pole.dot(t) * t
		At = P.cross(t).normalized() * self.sig
		Rw = frame_rot(ph, a0w, t, At)
		return Rw @ Gp, self.rot(th), th, miss


class Rig:
	def __init__(self, arm, land=None):
		self.R, self.h, self.tl = {}, {}, {}
		for b in arm.data.bones:
			self.R[b.name] = b.matrix_local.to_quaternion()
			self.h[b.name] = b.head_local.copy()
			self.tl[b.name] = b.tail_local.copy()
		self.Rm = {n: q.to_matrix() for n, q in self.R.items()}
		self.legs, self.arms = {}, {}
		self.k_foot, self.f_foot = {}, {}
		for s, side, sg in SIDES:
			self.legs[s] = Chain(self, side + "UpLeg", side + "Leg", side + "Foot", X, 1.0, KNEE_MIN)
			self.arms[s] = Chain(self, side + "Arm", side + "ForeArm", side + "Hand", Z, -sg, ELBOW_MIN)
			f = self.R[side + "Foot"] @ Y
			f = Vector((f.x, f.y, 0.0)).normalized()
			self.f_foot[s] = f
			self.k_foot[s] = f.cross(Z).normalized()  # rotation +phi about k = toes up
		self.land = land  # foot landmarks (heel, toe tip, ground) from the template mesh

	def side_bone(self, s, part):
		return ("Left" if s == "L" else "Right") + part


# ---------------------------------------------------------------- pose
def build_pose(rig, spec):
	"""spec -> (hips_off, G, P, info). See make_anims.py for the fields."""
	G, P = {}, {}
	info = {"miss": 0.0, "knee": {}, "elbow": {}}
	off = Vector(spec.get("hips_off", (0.0, 0.0, 0.0)))
	G["Hips"] = ypr(*spec.get("pelvis", (0.0, 0.0, 0.0)))
	P["Hips"] = rig.h["Hips"] + off

	def cpos(b):
		p = PARENT[b]
		return P[p] + G[p] @ (rig.h[b] - rig.h[p])

	# spine: chest world rotation distributed over Spine, Spine1, Spine2
	chest = ypr(*spec["chest"]) if "chest" in spec else G["Hips"]
	rel = short(G["Hips"].inverted() @ chest)
	breath = spec.get("breath", 0.0)
	g = G["Hips"]
	for b, w in zip(("Spine", "Spine1", "Spine2"), spec.get("spine_w", (0.3, 0.35, 0.35))):
		j = qpow(rel, w)
		if b != "Spine" and breath:
			j = j @ Rx(-0.5 * breath)
		g = g @ j
		G[b] = g
		P[b] = cpos(b)
	head = ypr(*spec["head"]) if "head" in spec else G["Spine2"]
	rel = short(G["Spine2"].inverted() @ head)
	G["Neck"] = G["Spine2"] @ qpow(rel, spec.get("neck_w", 0.45))
	P["Neck"] = cpos("Neck")
	G["Head"] = G["Spine2"] @ rel
	P["Head"] = cpos("Head")

	for s, side, sg in SIDES:
		# clavicle
		elev, prot = spec.get("clav_" + s, (0.0, 0.0))
		sh = side + "Shoulder"
		G[sh] = G["Spine2"] @ Rz(-sg * prot) @ Ry(-sg * elev)
		P[sh] = cpos(sh)
		ch = rig.arms[s]
		a, fa, hd = side + "Arm", side + "ForeArm", side + "Hand"
		arm = spec["arm_" + s]
		P[a] = cpos(a)
		hand_d0 = rig.R[hd] @ Y
		hand_n0 = -(rig.R[hd] @ Z)  # palm normal (T-pose palms face down)
		if "ik" in arm:
			pole = Vector(arm.get("pole", (0.0, 0.3, -1.0)))
			Ga, Jh, th, miss = ch.solve(G[sh], P[a], Vector(arm["ik"]), pole)
			info["miss"] = max(info["miss"], miss)
			G[a] = Ga
			if "hand" in arm:
				d1, n1 = arm["hand"]
				Gt = frame_rot(hand_d0, hand_n0, Vector(d1), Vector(n1))
				relh = (Ga @ Jh).inverted() @ Gt
				tw = qpow(twist_about(relh, ch.w0), arm.get("fa_share", 0.6))
				G[fa] = Ga @ Jh @ tw
				G[hd] = Gt
			else:
				G[fa] = Ga @ Jh @ qa(ch.w0, sg * arm.get("pron", 0.0))
				wf, wd, ph = arm.get("wrist", (0.0, 0.0, 0.0))
				G[hd] = G[fa] @ Ry(sg * wf) @ Rz(-sg * wd) @ qa(hand_d0, sg * ph)
			info["elbow"][s] = deg(ch.rest_flex + th)
		else:
			lower, flex, twist, elbow = arm["fk"][:4]
			pron = arm.get("pron", 0.0)
			ab = arm.get("abd_fwd", 0.0)   # extra rotation about the forward axis after flexion
			Ja = Ry(sg * ab) @ Rx(-flex) @ Ry(sg * lower) @ qa(ch.u0, sg * twist)
			G[a] = G[sh] @ Ja
			th = rad(elbow) - ch.rest_flex
			G[fa] = G[a] @ ch.rot(th) @ qa(ch.w0, sg * 0.6 * pron)
			wf, wd = arm.get("wrist", (0.0, 0.0))[:2]
			G[hd] = G[fa] @ qa(hand_d0, sg * 0.4 * pron) @ Ry(sg * wf) @ Rz(-sg * wd)
			info["elbow"][s] = elbow
		P[fa] = cpos(fa)
		P[hd] = cpos(hd)

		# leg
		leg = spec["leg_" + s]
		ul, lg, ft, toe = side + "UpLeg", side + "Leg", side + "Foot", side + "ToeBase"
		P[ul] = cpos(ul)
		lc = rig.legs[s]
		pole = Vector(leg.get("pole", FWD))
		Gu, Jk, th, miss = lc.solve(G["Hips"], P[ul], Vector(leg["ankle"]), pole)
		info["miss"] = max(info["miss"], miss)
		info["knee"][s] = deg(lc.rest_flex + th)
		G[ul] = Gu
		G[lg] = Gu @ Jk
		P[lg] = cpos(lg)
		k = rig.k_foot[s]
		G[ft] = Rz(leg.get("yaw", 0.0)) @ Quaternion(k, rad(leg.get("phi", 0.0)))
		P[ft] = cpos(ft)
		G[toe] = G[ft] @ Quaternion(k, rad(leg.get("mtp", 0.0)))
		P[toe] = cpos(toe)
	return off, G, P, info


def local_quats(rig, off, G):
	Q = {}
	for b in BONES:
		p = PARENT[b]
		J = G[b] if p is None else G[p].inverted() @ G[b]
		Q[b] = (rig.R[b].inverted() @ J @ rig.R[b]).normalized()
	loc = rig.Rm["Hips"].inverted() @ off
	return Q, loc
