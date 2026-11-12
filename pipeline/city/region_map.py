"""The region: Navkent's old town + the country road west to the small town of
Tolzor -> game/data/city/region.json (+ reference/region_map.png with --debug).

The country road's shape is the real Urganch - Qo'shko'pir road (OSRM route
over OpenStreetMap data, reference/osm/route_urganch_qoshkopir.json): its
21 km between the two towns, scaled by SCALE, turned to leave Navkent due
west. Names stay fictional (Navkent, Tolzor, the villages).

Along the road (chainage s in metres from Navkent's west ring junction):
villages with their side streets, canals the road bridges, the YPX post at
the town's edge, a methane station, fixed speed cameras, bus stops and the
speed limits (YHQ 78-80 as tabulated on the AvtoSmart site,
variant-vision-quiz-main/src/data/seo/yodlash-kerak.json: 70 in a settlement,
100 outside for cars, 30 by a school; 40 at the post, signed).

    py pipeline/city/region_map.py [--debug]
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import navkent_map as nk  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "game" / "data" / "city" / "region.json"
ROUTE = ROOT / "reference" / "osm" / "route_urganch_qoshkopir.json"
DEBUG_PNG = ROOT / "reference" / "region_map.png"

TRASSA, QISHLOQ = "trassa", "qishloq"
SCALE = 0.5
OUTSKIRTS = 700.0 # straight stretch out of town before the real road's shape
ROAD_NAME = "Tolzor yo'li"

# Settlements on the road: key (sign faces 5.23-<key>), name, chainage range,
# side streets [(s, side, length, name)] (side +1: right of a driver heading
# out to Tolzor, i.e. the ccw side of the road's direction).
VILLAGES = [
    {"key": "kokterak", "name": "Ko'kterak", "s0": 2150.0, "s1": 3450.0,
     "streets": [(2700.0, 1, 330.0, "Ko'kterak ko'chasi"), (3050.0, -1, 260.0, "Bog' ko'chasi")]},
    {"key": "oqariq", "name": "Oqariq", "s0": 4950.0, "s1": 6000.0,
     "streets": [(5450.0, -1, 300.0, "Oqariq ko'chasi")]},
    {"key": "gulobod", "name": "Gulobod", "s0": 8350.0, "s1": 9350.0,
     "streets": [(8800.0, 1, 280.0, "Gulobod ko'chasi"), (9100.0, -1, 220.0, "Maktab ko'chasi")]},
]
CITY_LIMIT = 300.0 # Navkent's 5.24 board
POST = 600.0 # the YPX post (inbound side)
POST_ZONE = (420.0, 780.0) # 40 km/h past the post
FEATURES = [
    {"kind": "post", "s": POST, "side": -1},
    {"kind": "canal", "s": 1500.0, "angle": 12.0, "name": "Qoraariq kanali"},
    {"kind": "canal", "s": 6450.0, "angle": -18.0, "name": "Yangiariq kanali"},
    {"kind": "metan", "s": 4300.0, "side": -1},
    {"kind": "radar", "s": 2900.0},
    {"kind": "radar", "s": 7350.0},
    {"kind": "radar", "s": 9000.0},
]


def osm_line() -> list[tuple[float, float]]:
    """The intercity part of the real road, in metres (x east, z south),
    scaled, from its start at (0, 0), heading due west."""
    d = json.loads(ROUTE.read_text(encoding="utf-8"))
    coords = d["routes"][0]["geometry"]["coordinates"]
    lat0 = math.radians(41.54)
    pts = [((lo - 60.6316) * 111320.0 * math.cos(lat0), -(la - 41.5506) * 110540.0) for lo, la in coords]
    cum = [0.0]
    for i in range(1, len(pts)):
        cum.append(cum[-1] + math.dist(pts[i - 1], pts[i]))
    # Urganch's streets end ~5.3 km into the route, Qo'shko'pir's begin ~26.6 km.
    part = [p for p, c in zip(pts, cum) if 5300.0 <= c <= 26600.0]
    x0, z0 = part[0]
    part = [((x - x0) * SCALE, (z - z0) * SCALE) for x, z in part]
    # Turn so the whole road runs west, a little north of west (the town's
    # avenue leaves due west; the smoothing bends the road into its course).
    v = part[-1]
    rot = math.radians(-172.0) - math.atan2(v[1], v[0])
    c, s = math.cos(rot), math.sin(rot)
    return [(x * c - z * s, x * s + z * c) for x, z in part]


def chaikin(pts: list, n: int) -> list:
    for _ in range(n):
        out = [pts[0]]
        for a, b in zip(pts, pts[1:]):
            out.append((a[0] * 0.75 + b[0] * 0.25, a[1] * 0.75 + b[1] * 0.25))
            out.append((a[0] * 0.25 + b[0] * 0.75, a[1] * 0.25 + b[1] * 0.75))
        out.append(pts[-1])
        pts = out
    return pts


def smooth(pts: list, half: int) -> list:
    """Moving average over 2*half+1 points; the ends stay where they are."""
    out = list(pts)
    for i in range(1, len(pts) - 1):
        k = min(half, i, len(pts) - 1 - i)
        xs = pts[i - k:i + k + 1]
        out[i] = (sum(p[0] for p in xs) / len(xs), sum(p[1] for p in xs) / len(xs))
    return out


def resample(pts: list, step: float) -> list:
    out = [pts[0]]
    carry = 0.0
    for a, b in zip(pts, pts[1:]):
        seg = math.dist(a, b)
        t = step - carry
        while t <= seg:
            f = t / seg
            out.append((a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f))
            t += step
        carry = seg - (t - step)
    if math.dist(out[-1], pts[-1]) > step * 0.3:
        out.append(pts[-1])
    return out


def douglas_peucker(pts: list, tol: float) -> list:
    keep = [False] * len(pts)
    keep[0] = keep[-1] = True
    stack = [(0, len(pts) - 1)]
    while stack:
        i, j = stack.pop()
        a, b = pts[i], pts[j]
        L = math.dist(a, b) or 1e-9
        best, k = -1.0, -1
        for m in range(i + 1, j):
            p = pts[m]
            dist = abs((b[0] - a[0]) * (a[1] - p[1]) - (a[0] - p[0]) * (b[1] - a[1])) / L
            if dist > best:
                best, k = dist, m
        if best > tol:
            keep[k] = True
            stack += [(i, k), (k, j)]
    return [p for p, f in zip(pts, keep) if f]


def _seg_dist(p, a, b) -> float:
    ax, az = b[0] - a[0], b[1] - a[1]
    L2 = ax * ax + az * az or 1e-9
    t = max(0.0, min(1.0, ((p[0] - a[0]) * ax + (p[1] - a[1]) * az) / L2))
    return math.dist(p, (a[0] + ax * t, a[1] + az * t))


def chainage(pts: list) -> list[float]:
    cum = [0.0]
    for a, b in zip(pts, pts[1:]):
        cum.append(cum[-1] + math.dist(a, b))
    return cum


def point_at(pts: list, cum: list, s: float) -> tuple[tuple[float, float], tuple[float, float]]:
    for i in range(1, len(pts)):
        if cum[i] >= s or i == len(pts) - 1:
            a, b = pts[i - 1], pts[i]
            seg = cum[i] - cum[i - 1] or 1e-9
            f = min(max((s - cum[i - 1]) / seg, 0.0), 1.0)
            d = ((b[0] - a[0]) / seg, (b[1] - a[1]) / seg)
            return (a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f), d
    return pts[-1], (1.0, 0.0)


def insert_at(pts: list, s_list: list[float], snap: float = 12.0) -> tuple[list, list[int]]:
    """Polyline with a vertex at each chainage in s_list (an existing vertex
    within `snap` m is moved there instead); returns the vertex indices."""
    pts = list(pts)
    for s in sorted(s_list):
        cum = chainage(pts)
        near = min(range(len(pts)), key=lambda i: abs(cum[i] - s))
        if abs(cum[near] - s) < snap and 0 < near < len(pts) - 1:
            pts[near] = point_at(pts, cum, s)[0]
            continue
        p, _ = point_at(pts, cum, s)
        i = next(i for i in range(1, len(pts)) if cum[i] > s)
        pts.insert(i, p)
    cum = chainage(pts)
    idx = [min(range(len(pts)), key=lambda i: abs(cum[i] - s)) for s in s_list]
    return pts, idx


def build() -> dict:
    city = nk.build()
    net = nk.Net()
    net.nodes = [dict(n, zone="navkent") for n in city["nodes"]]
    net.edges = [dict(e) for e in city["edges"]]
    # Navkent's west ring junction on the bazaar avenue (row 3 of the grid).
    exit_id = min(net.nodes, key=lambda n: math.dist(n["p"], (-480.0, 0.0)))["id"]
    ex, ez = net.nodes[exit_id]["p"]

    # The road: out of town due west, then the real road's shape.
    real = osm_line()
    start = (ex - OUTSKIRTS, ez)
    line = [(ex, ez), (ex - OUTSKIRTS * 0.5, ez)] + [(start[0] + x, start[1] + z) for x, z in real]
    # A country road for 100 km/h: the route's junction turns (a village
    # crossroads, a canal bridge) eased into curves of 150 m and more.
    line = resample(line, 10.0)
    for _ in range(3):
        line = smooth(line, 15)
    line = douglas_peucker(line, 0.3)
    # Vertices where the limits change and where the side streets join.
    marks = [CITY_LIMIT, POST_ZONE[0], POST_ZONE[1]]
    for v in VILLAGES:
        marks += [v["s0"], v["s1"]] + [st[0] for st in v["streets"]]
    line, idx = insert_at(line, marks)
    line[0] = (ex, ez)
    cum = chainage(line)
    length = cum[-1]

    def limit_at(s: float) -> int:
        if s < CITY_LIMIT:
            return 70
        if POST_ZONE[0] <= s <= POST_ZONE[1]:
            return 40
        for v in VILLAGES:
            if v["s0"] <= s <= v["s1"]:
                return 70
        return 100

    ids = [exit_id]
    for p in line[1:]:
        net.nodes.append({"id": len(net.nodes), "p": [round(p[0], 2), round(p[1], 2)], "signal": False,
                          "zone": "rural"})
        ids.append(len(net.nodes) - 1)
    for k in range(1, len(ids)):
        mid = (cum[k - 1] + cum[k]) * 0.5
        net.edges.append({"a": ids[k - 1], "b": ids[k], "type": TRASSA, "name": ROAD_NAME,
                          "limit": limit_at(mid)})

    # Side streets of the villages: dead ends at right angles off the road.
    for v in VILLAGES:
        for s, side, L, name in v["streets"]:
            k = min(range(len(cum)), key=lambda i: abs(cum[i] - s))
            p, d = point_at(line, cum, s)
            nrm = (-d[1] * side, d[0] * side)
            prev = ids[k]
            steps = 2
            for j in range(1, steps + 1):
                q = (p[0] + nrm[0] * L * j / steps, p[1] + nrm[1] * L * j / steps)
                net.nodes.append({"id": len(net.nodes), "p": [round(q[0], 2), round(q[1], 2)], "signal": False,
                                  "zone": "rural"})
                net.edges.append({"a": prev, "b": len(net.nodes) - 1, "type": QISHLOQ, "name": name, "limit": 40})
                prev = len(net.nodes) - 1

    # Tolzor: a small grid town where the road ends, the road its main street.
    e = line[-1]
    d = ((line[-1][0] - line[-2][0]), (line[-1][1] - line[-2][1]))
    dl = math.hypot(*d)
    d = (d[0] / dl, d[1] / dl)
    n = (-d[1], d[0])
    us = [0.0, 150.0, 300.0, 430.0]
    vs = [-135.0, 0.0, 135.0]
    grid = {}
    for i, u in enumerate(us):
        for j, w in enumerate(vs):
            if i == 0 and j == 1:
                grid[(i, j)] = ids[-1]
                net.nodes[ids[-1]]["zone"] = "tolzor"
                continue
            p = (e[0] + d[0] * u + n[0] * w, e[1] + d[1] * u + n[1] * w)
            net.nodes.append({"id": len(net.nodes), "p": [round(p[0], 2), round(p[1], 2)],
                              "signal": (i, j) in ((1, 1), (2, 1)), "zone": "tolzor"})
            grid[(i, j)] = len(net.nodes) - 1
    rows = ["Bog'bon ko'chasi", "Mustaqillik ko'chasi", "Paxtakor ko'chasi"]
    cols = ["Sharq ko'chasi", "Navro'z ko'chasi", "Tinchlik ko'chasi", "G'arb ko'chasi"]
    for j in range(len(vs)):
        for i in range(len(us) - 1):
            kind = nk.AVENUE if j == 1 else nk.STREET
            net.edges.append({"a": grid[(i, j)], "b": grid[(i + 1, j)], "type": kind, "name": rows[j]})
    for i in range(len(us)):
        for j in range(len(vs) - 1):
            kind = nk.LANE if i in (0, 3) else nk.STREET
            net.edges.append({"a": grid[(i, j)], "b": grid[(i, j + 1)], "type": kind, "name": cols[i]})

    def town(u: float, w: float) -> list[float]:
        return [round(e[0] + d[0] * u + n[0] * w, 1), round(e[1] + d[1] * u + n[1] * w, 1)]

    landmarks = list(city["landmarks"]) + [
        {"kind": "bazaar", "p": town(225.0, 67.0), "name": "Tolzor bozori"},
        {"kind": "park", "p": town(75.0, -67.0), "name": "Tolzor bog'i"},
        {"kind": "school", "p": town(365.0, -67.0), "name": "3-maktab"},
        {"kind": "mosque", "p": town(365.0, 67.0), "name": "Tolzor masjidi"},
    ]

    feats = [dict(f) for f in FEATURES]
    # Bus stops at both ends of each village, on both sides.
    for v in VILLAGES:
        for s in (v["s0"] + 120.0, v["s1"] - 140.0):
            feats.append({"kind": "bus_stop", "s": s, "side": 1})
            feats.append({"kind": "bus_stop", "s": s + 40.0, "side": -1})
    for k in range(1, int(length // 1000) + 1):
        feats.append({"kind": "km", "s": k * 1000.0, "value": k})

    # School zones (YHQ: 30 km/h near a school or kindergarten): the roads
    # round each school.
    pts = {nd["id"]: nd["p"] for nd in net.nodes}
    for lm in landmarks:
        if lm["kind"] != "school":
            continue
        for e in net.edges:
            if e["type"] not in (nk.AVENUE, nk.STREET):
                continue
            if _seg_dist(lm["p"], pts[e["a"]], pts[e["b"]]) < 95.0:
                e["limit"] = 30
                e["school"] = True

    zones = {}
    for nd in net.nodes:
        z = nd.get("zone", "navkent")
        x, y = nd["p"]
        r = zones.setdefault(z, [x, y, x, y])
        r[0], r[1], r[2], r[3] = min(r[0], x), min(r[1], y), max(r[2], x), max(r[3], y)

    return {
        "name": "Navkent viloyati",
        "nodes": net.nodes,
        "edges": net.edges,
        "landmarks": landmarks,
        "river": city["river"],
        "spawn": city["spawn"],
        "zones": zones,
        "region": {
            "road": ROAD_NAME,
            "line": [[round(x, 2), round(z, 2)] for x, z in line],
            "length": round(length, 1),
            "city_limit": CITY_LIMIT,
            "post_zone": list(POST_ZONE),
            "villages": [{k: v[k] for k in ("key", "name", "s0", "s1")} for v in VILLAGES],
            "features": feats,
            "town": {"key": "tolzor", "name": "Tolzor", "s": round(length, 1)},
        },
    }


def draw_debug(data: dict) -> None:
    from PIL import Image, ImageDraw

    xs = [n["p"][0] for n in data["nodes"]]
    zs = [n["p"][1] for n in data["nodes"]]
    x0, x1, z0, z1 = min(xs) - 300, max(xs) + 300, min(zs) - 300, max(zs) + 300
    k = 1800.0 / (x1 - x0)
    w, h = 1800, int((z1 - z0) * k) + 1
    img = Image.new("RGB", (w, h), (52, 62, 40))
    dr = ImageDraw.Draw(img)

    def P(p):
        return ((p[0] - x0) * k, (p[1] - z0) * k)

    pts = {nd["id"]: nd["p"] for nd in data["nodes"]}
    col = {TRASSA: (210, 210, 200), QISHLOQ: (170, 150, 120)}
    for e in data["edges"]:
        dr.line([P(pts[e["a"]]), P(pts[e["b"]])], fill=col.get(e["type"], (140, 140, 145)), width=2)
    reg = data["region"]
    line = reg["line"]
    cum = chainage([tuple(p) for p in line])
    for v in reg["villages"]:
        for s in (v["s0"], v["s1"]):
            p, _ = point_at(line, cum, s)
            dr.ellipse([P(p)[0] - 4, P(p)[1] - 4, P(p)[0] + 4, P(p)[1] + 4], outline=(250, 220, 90))
        p, _ = point_at(line, cum, (v["s0"] + v["s1"]) / 2)
        dr.text((P(p)[0], P(p)[1] + 10), v["name"], fill=(250, 230, 140))
    for f in reg["features"]:
        p, _ = point_at(line, cum, f["s"])
        c = {"radar": (255, 60, 60), "post": (60, 160, 255), "canal": (80, 160, 220), "metan": (120, 230, 120)}
        if f["kind"] in c:
            dr.rectangle([P(p)[0] - 5, P(p)[1] - 5, P(p)[0] + 5, P(p)[1] + 5], fill=c[f["kind"]])
    DEBUG_PNG.parent.mkdir(parents=True, exist_ok=True)
    img.save(DEBUG_PNG)
    print("wrote", DEBUG_PNG)


def main() -> None:
    data = build()
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(data, ensure_ascii=False, indent=0), encoding="utf-8")
    line = data["region"]["line"]
    worst = 0.0
    for a, b, c in zip(line, line[1:], line[2:]):
        d0 = math.atan2(b[1] - a[1], b[0] - a[0])
        d1 = math.atan2(c[1] - b[1], c[0] - b[0])
        worst = max(worst, abs((d1 - d0 + math.pi) % (2 * math.pi) - math.pi))
    seg = [math.dist(a, b) for a, b in zip(line, line[1:])]
    print(f"wrote {OUT}: {len(data['nodes'])} nodes, {len(data['edges'])} edges, road "
          f"{data['region']['length'] / 1000:.2f} km in {len(line) - 1} pieces "
          f"(shortest {min(seg):.0f} m, sharpest bend {math.degrees(worst):.1f} deg)")
    if "--debug" in sys.argv:
        draw_debug(data)


if __name__ == "__main__":
    main()
