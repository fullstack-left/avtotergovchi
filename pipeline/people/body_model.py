# Template body data for make_anims.py checks (runs inside Blender).
# Imports assets-src/people/source/police_man_rigged.glb once, maps its skin
# weights onto the 22 skeleton bones (fingers -> Hand, end bones -> parent)
# and caches rest vertices + weights in work/anims/template_body.npz.
# Provides: foot landmarks (heel / toe tip / ground), numpy linear-blend
# skinning, and per-bone "star" volume tables of the torso, thighs and head
# to measure how deep arm / hand vertices go into the body.
import os, re
import numpy as np
import bpy
from mathutils import Vector

from anim_lib import BONES, PARENT

BI = {b: i for i, b in enumerate(BONES)}
BODY_BONES = ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head", "LeftUpLeg", "RightUpLeg"]
ARM_TEST = {"L": ["LeftForeArm", "LeftHand"], "R": ["RightForeArm", "RightHand"]}


def clean(name):
	return re.sub(r"_\d+$", "", name.split(":")[-1])


def load_template(glb, cache):
	if os.path.exists(cache) and os.path.getmtime(cache) > os.path.getmtime(glb):
		d = np.load(cache)
		return {k: d[k] for k in d.files}
	pre = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=glb)
	new = [o for o in bpy.data.objects if o not in pre]
	arm = next(o for o in new if o.type == "ARMATURE")
	bmap = {}
	for b in arm.data.bones:
		x = b
		while x is not None and clean(x.name) not in BI:
			x = x.parent
		bmap[b.name] = BI[clean(x.name)] if x is not None else BI["Hips"]
	hips = next(b for b in arm.data.bones if clean(b.name) == "Hips")
	hw = arm.matrix_world @ hips.head_local
	off = np.array([hw.x, hw.y, 0.0])
	verts, weights, part = [], [], []
	for pi, o in enumerate(o for o in new if o.type == "MESH" and len(o.vertex_groups)):
		mw = o.matrix_world
		gname = {g.index: g.name for g in o.vertex_groups}
		for v in o.data.vertices:
			w = np.zeros(len(BONES))
			for g in v.groups:
				n = gname[g.group]
				if n in bmap:
					w[bmap[n]] += g.weight
			if w.sum() <= 1e-6:
				continue
			p = mw @ v.co
			verts.append((p.x, p.y, p.z))
			weights.append(w / w.sum())
			part.append(pi)
	data = {"verts": np.array(verts) - off, "weights": np.array(weights), "part": np.array(part), "off": off}
	for o in new:
		bpy.data.objects.remove(o, do_unlink=True)
	for coll in (bpy.data.meshes, bpy.data.armatures, bpy.data.materials, bpy.data.images):
		for x in list(coll):
			if x.users == 0:
				coll.remove(x)
	np.savez(cache, **data)
	return data


class Body:
	def __init__(self, data, rig):
		self.rig = rig
		self.v = data["verts"]
		self.w = data["weights"]
		self.dom = self.w.argmax(1)
		self.wmax = self.w.max(1)
		self.rest = np.zeros((len(BONES), 4, 4))
		for i, b in enumerate(BONES):
			m = np.eye(4)
			m[:3, :3] = np.array(rig.Rm[b])
			m[:3, 3] = np.array(rig.h[b])
			self.rest[i] = m
		self.rest_inv = np.linalg.inv(self.rest)
		self.vh = np.c_[self.v, np.ones(len(self.v))]
		self._landmarks()
		self._tables()
		self.arm_idx = {s: np.where(np.isin(self.dom, [BI[b] for b in bs]))[0] for s, bs in ARM_TEST.items()}

	# ---- feet
	def _landmarks(self):
		self.ground = float(self.v[np.isin(self.dom, [BI[b] for b in
			("LeftFoot", "LeftToeBase", "RightFoot", "RightToeBase")]), 2].min())
		self.foot = {}
		for s, side in (("L", "Left"), ("R", "Right")):
			idx = np.where(np.isin(self.dom, [BI[side + "Foot"], BI[side + "ToeBase"]]))[0]
			fv = self.v[idx]
			bot = fv[fv[:, 2] < self.ground + 0.006]
			heel_y = bot[:, 1].max()
			hb = bot[bot[:, 1] > heel_y - 0.012]
			heel = np.array([hb[:, 0].mean(), heel_y, self.ground])
			# toe pivot: the shoe has toe spring, so take the support point of
			# the toe segment when it is pitched 14 deg nose-down about the MTP joint
			ti = np.where(self.dom == BI[side + "ToeBase"])[0]
			jm = np.array(self.rig.h[side + "ToeBase"])
			k = np.array(self.rig.k_foot[s])
			a = np.radians(-14.0)
			rel = self.v[ti] - jm
			rz = (rel * np.cos(a) + np.cross(k, rel) * np.sin(a) + np.outer(rel @ k, k) * (1 - np.cos(a)))[:, 2]
			toe = self.v[ti[np.argmin(rz)]].copy()
			sole = idx[self.v[idx, 2] < self.ground + 0.010]
			self.foot[s] = {"heel": heel, "toe": toe, "idx": idx, "sole": sole}

	# ---- skinning
	def skin_mats(self, M):
		"""M: (22,4,4) posed bone matrices (armature space) -> skin matrices."""
		return M @ self.rest_inv

	def skin(self, S, idx=None):
		vh = self.vh if idx is None else self.vh[idx]
		w = self.w if idx is None else self.w[idx]
		out = np.zeros((len(vh), 3))
		for i in range(len(BONES)):
			wi = w[:, i]
			nz = wi > 0
			if nz.any():
				out[nz] += wi[nz, None] * (vh[nz] @ S[i].T)[:, :3]
		return out

	# ---- body volume tables
	NA = 24
	DY = 0.02

	def _tables(self):
		self.tab = {}
		for b in BODY_BONES:
			i = BI[b]
			sel = (self.dom == i) & (self.wmax > 0.4)
			if sel.sum() < 20:
				continue
			q = (self.v[sel] - self.rest[i, :3, 3]) @ self.rest[i, :3, :3]
			y0 = q[:, 1].min()
			ny = int((q[:, 1].max() - y0) / self.DY) + 1
			r = np.hypot(q[:, 0], q[:, 2])
			a = ((np.arctan2(q[:, 2], q[:, 0]) + np.pi) / (2 * np.pi) * self.NA).astype(int) % self.NA
			yb = ((q[:, 1] - y0) / self.DY).astype(int)
			t = np.full((ny, self.NA), -1.0)
			np.maximum.at(t, (yb, a), r)
			self.tab[b] = (y0, t)

	def penetration(self, S, pts):
		"""Max depth (m) of posed points inside any body-bone volume, and which bone."""
		best, who = 0.0, ""
		ph = np.c_[pts, np.ones(len(pts))]
		for b in BODY_BONES:
			if b not in self.tab:
				continue
			i = BI[b]
			y0, t = self.tab[b]
			rp = ph @ np.linalg.inv(S[i]).T  # back to rest space of this bone's region
			q = (rp[:, :3] - self.rest[i, :3, 3]) @ self.rest[i, :3, :3]
			yb = np.floor((q[:, 1] - y0) / self.DY).astype(int)
			ok = (yb >= 0) & (yb < t.shape[0])
			if not ok.any():
				continue
			r = np.hypot(q[ok, 0], q[ok, 2])
			a = ((np.arctan2(q[ok, 2], q[ok, 0]) + np.pi) / (2 * np.pi) * self.NA).astype(int) % self.NA
			rt = t[yb[ok], a]
			d = np.where(rt > 0, rt - r, -1.0)
			m = float(d.max())
			if m > best:
				best, who = m, b
		return best, who
