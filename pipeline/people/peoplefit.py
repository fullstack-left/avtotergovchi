# Mesh measuring helpers for fitting the shared skeleton to a body:
# exact plane cross-sections (split into connected loops), torso width and
# depth, limb centres. numpy only; coordinates are world space (Z up,
# facing -Y, soles at z = 0). Works on low-poly meshes too, because it
# intersects edges with the plane instead of collecting nearby vertices.
import numpy as np


class MeshData:
	def __init__(self, V, T):
		self.V = np.asarray(V, float)
		self.T = np.asarray(T, np.int64)
		e = np.concatenate([self.T[:, [0, 1]], self.T[:, [1, 2]], self.T[:, [2, 0]]])
		e.sort(axis=1)
		self.E, inv = np.unique(e, axis=0, return_inverse=True)
		self.TE = inv.reshape(3, -1).T


def meshdata_from_objects(objs, evaluated=True):
	import bpy
	dg = bpy.context.evaluated_depsgraph_get()
	Vs, Ts, off = [], [], 0
	for o in objs:
		oe = o.evaluated_get(dg) if evaluated else o
		me = oe.to_mesh()
		me.calc_loop_triangles()
		n = len(me.vertices)
		co = np.empty(n * 3)
		me.vertices.foreach_get("co", co)
		co = co.reshape(-1, 3)
		mw = np.array(o.matrix_world)
		co = co @ mw[:3, :3].T + mw[:3, 3]
		t = np.empty(len(me.loop_triangles) * 3, dtype=np.int64)
		me.loop_triangles.foreach_get("vertices", t)
		Vs.append(co)
		Ts.append(t.reshape(-1, 3) + off)
		off += n
		oe.to_mesh_clear()
	return MeshData(np.concatenate(Vs), np.concatenate(Ts))


def _basis(n):
	n = np.asarray(n, float)
	n = n / np.linalg.norm(n)
	a = np.array([1.0, 0, 0]) if abs(n[0]) < 0.9 else np.array([0, 1.0, 0])
	u = np.cross(n, a)
	u /= np.linalg.norm(u)
	v = np.cross(n, u)
	return n, u, v


def section(md, p, n):
	"""Cross-section of the mesh with the plane (p, n): a list of loops, each
	an (S, 2, 3) array of segments."""
	n = np.asarray(n, float)
	n = n / np.linalg.norm(n)
	d = (md.V - p) @ n
	d0, d1 = d[md.E[:, 0]], d[md.E[:, 1]]
	cross = (d0 < 0) != (d1 < 0)
	t = np.where(cross, d0 / np.where(cross, d0 - d1, 1), 0)
	P = md.V[md.E[:, 0]] + (md.V[md.E[:, 1]] - md.V[md.E[:, 0]]) * t[:, None]
	c = cross[md.TE]
	tm = c.sum(1) == 2
	if not tm.any():
		return []
	te = md.TE[tm]
	cc = c[tm]
	# the two crossing edges of each triangle
	idx = np.argsort(~cc, axis=1, kind="stable")[:, :2]
	a = te[np.arange(len(te)), idx[:, 0]]
	b = te[np.arange(len(te)), idx[:, 1]]
	# union-find over edge ids
	parent = {}

	def find(x):
		r = x
		while parent.get(r, r) != r:
			r = parent[r]
		while parent.get(x, x) != r:
			nx = parent[x]
			parent[x] = r
			x = nx
		return r
	for x, y in zip(a.tolist(), b.tolist()):
		rx, ry = find(x), find(y)
		if rx != ry:
			parent[rx] = ry
	roots = np.array([find(x) for x in a.tolist()])
	loops = []
	for r in np.unique(roots):
		m = roots == r
		loops.append(np.stack([P[a[m]], P[b[m]]], axis=1))
	return loops


def loop_points(lp):
	return lp.reshape(-1, 3)


def nearest_loop(loops, p, r=None):
	best, bd = None, 1e9
	for lp in loops:
		pts = loop_points(lp)
		d = np.linalg.norm(pts - p, axis=1).min()
		if r is not None:
			c = pts.mean(0)
			if np.linalg.norm(c - p) > r and d > r * 0.5:
				continue
		if d < bd:
			best, bd = lp, d
	return best


def loop_containing(loops, p, n):
	"""The loop that surrounds point p (in the plane), else the nearest one."""
	n, u, v = _basis(n)
	best, ba = None, 1e9
	for lp in loops:
		pts = loop_points(lp) - p
		a, b = pts @ u, pts @ v
		if a.min() < 0 < a.max() and b.min() < 0 < b.max():
			area = (a.max() - a.min()) * (b.max() - b.min())
			if area < ba:
				best, ba = lp, area
	return best if best is not None else nearest_loop(loops, p)


def slice_centre(md, p, n, r=None, iters=3, mode="contain", side=0):
	"""Centre (bounding-box middle in the plane) of the loop around p.
	side=+1/-1 keeps only that side of x = 0 (a thigh whose loop is still
	joined to the other one at the crotch)."""
	p = np.asarray(p, float).copy()
	n, u, v = _basis(n)
	cnt = 0
	for _ in range(iters):
		loops = section(md, p, n)
		if not loops:
			return p, 0
		lp = loop_containing(loops, p, n) if mode == "contain" else nearest_loop(loops, p, r)
		pts = loop_points(lp)
		if side:
			ps = pts[pts[:, 0] * side > 0.005]
			if len(ps) >= 4:
				pts = ps
		if r is not None:
			dd = pts - p
			dd -= np.outer(dd @ n, n)
			keep = np.linalg.norm(dd, axis=1) < r
			if keep.sum() >= 4:
				pts = pts[keep]
		a, b = (pts - p) @ u, (pts - p) @ v
		p = p + u * (a.min() + a.max()) / 2 + v * (b.min() + b.max()) / 2
		cnt = len(pts)
	return p, cnt


def slice_extent(md, p, n):
	"""(width along u, width along v, u, v) of the loop around p."""
	n, u, v = _basis(n)
	loops = section(md, p, n)
	if not loops:
		return 0.0, 0.0, u, v
	lp = loop_containing(loops, p, n)
	pts = loop_points(lp) - p
	a, b = pts @ u, pts @ v
	return a.max() - a.min(), b.max() - b.min(), u, v


def torso_loop(md, z, y0=None):
	loops = section(md, np.array([0, 0 if y0 is None else y0, z]), np.array([0, 0, 1.0]))
	if not loops:
		return None
	p = np.array([0.0, 0.0 if y0 is None else y0, z])
	return loop_containing(loops, p, np.array([0, 0, 1.0]))


def torso_halfwidth(md, z, y0=None):
	lp = torso_loop(md, z, y0)
	if lp is None:
		return 0.0
	pts = loop_points(lp)
	return (pts[:, 0].max() - pts[:, 0].min()) / 2


def _cross_x0(lp, x0=0.0):
	ys = []
	for s in lp:
		a, b = s[0], s[1]
		if (a[0] - x0) * (b[0] - x0) <= 0 and a[0] != b[0]:
			t = (x0 - a[0]) / (b[0] - a[0])
			ys.append(a[1] + t * (b[1] - a[1]))
	return ys


def depth_range(md, z, xw=0.05):
	"""Front (min y) and back (max y) of the outermost surface near the
	mid-line (|x| < xw) at height z."""
	loops = section(md, np.array([0, 0, z]), np.array([0, 0, 1.0]))
	if not loops:
		return None
	pts = np.concatenate([loop_points(lp) for lp in loops])
	for w in (xw, xw * 1.6, xw * 2.5):
		s = pts[np.abs(pts[:, 0]) < w]
		if len(s) >= 2 and s[:, 1].max() - s[:, 1].min() > 0.03:
			return s[:, 1].min(), s[:, 1].max()
	return None


def depth_frac(md, z, y, **kw):
	r = depth_range(md, z, **kw)
	if r is None:
		return None
	return (y - r[0]) / (r[1] - r[0])


def depth_at(md, z, f, **kw):
	r = depth_range(md, z, **kw)
	if r is None:
		return None
	return r[0] + f * (r[1] - r[0])


def limb_tip(V, sign, from_pt, zmin, xmin=0.0):
	"""Fingertip of a T- or A-pose arm: the vertex farthest from the shoulder
	on that side, above zmin and further out than xmin."""
	m = (V[:, 0] * sign > xmin) & (V[:, 2] > zmin)
	s = V[m]
	d = np.linalg.norm(s - from_pt, axis=1)
	return s[np.argmax(d)]
