"""Navkent road network -> game/data/city/navkent.json (+ a debug picture).

The game builds every road, junction, kerb, ariq, sidewalk, block and house
from this one file at load time (src/city/road_network.gd, city_builder.gd),
so the town is edited here, not in meshes.

Coordinates: metres, x east, z south (Godot's top view), origin at the
Bozor chorrahasi junction. Roads are straight edges between nodes; a bend is
a chain of nodes of degree 2.

    py pipeline/city/navkent_map.py            # writes the json
    py pipeline/city/navkent_map.py --debug    # and reference/navkent_map.png
"""
from __future__ import annotations

import json
import math
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "game" / "data" / "city" / "navkent.json"
DEBUG_PNG = ROOT / "reference" / "navkent_map.png"

# Road types; their cross-sections live in the game (RoadNetwork.TYPES).
AVENUE, STREET, LANE = "avenue", "street", "lane"

rng = random.Random(20261112)


class Net:
    def __init__(self) -> None:
        self.nodes: list[dict] = []
        self.edges: list[dict] = []
        self._index: dict[tuple[int, int], int] = {}

    def node(self, x: float, z: float, key: tuple[int, int] | None = None, signal: bool = False) -> int:
        if key is not None and key in self._index:
            n = self._index[key]
            self.nodes[n]["signal"] = self.nodes[n]["signal"] or signal
            return n
        self.nodes.append({"id": len(self.nodes), "p": [round(x, 2), round(z, 2)], "signal": signal})
        if key is not None:
            self._index[key] = len(self.nodes) - 1
        return len(self.nodes) - 1

    def edge(self, a: int, b: int, kind: str, name: str = "") -> None:
        if a == b:
            return
        for e in self.edges:
            if {e["a"], e["b"]} == {a, b}:
                return
        self.edges.append({"a": a, "b": b, "type": kind, "name": name})

    def chain(self, pts: list[tuple[float, float]], kind: str, name: str, first: int, last: int) -> None:
        """A bent road from node `first` through pts to node `last`."""
        prev = first
        for x, z in pts:
            n = self.node(x, z)
            self.edge(prev, n, kind, name)
            prev = n
        self.edge(prev, last, kind, name)

    def planarize(self, snap: float = 16.0) -> None:
        """Every crossing of two edges becomes a junction node. A bend node of
        the crossing road within `snap` m of the crossing moves onto it
        instead (no stub of a few metres between two junctions)."""
        changed = True
        while changed:
            changed = False
            for i, e in enumerate(self.edges):
                for j in range(i + 1, len(self.edges)):
                    f = self.edges[j]
                    if {e["a"], e["b"]} & {f["a"], f["b"]}:
                        continue
                    hit = _cross(self.nodes[e["a"]]["p"], self.nodes[e["b"]]["p"],
                                 self.nodes[f["a"]]["p"], self.nodes[f["b"]]["p"])
                    if hit is None:
                        continue
                    self._split(i, j, hit, snap)
                    changed = True
                    break
                if changed:
                    break

    def merge_close(self, dist: float = 18.0) -> None:
        """Nodes closer than `dist` become one (the busier one stays where it
        is); node ids are renumbered."""
        while True:
            pair = None
            for e in self.edges:
                if math.dist(self.nodes[e["a"]]["p"], self.nodes[e["b"]]["p"]) < dist:
                    pair = (e["a"], e["b"])
                    break
            if pair is None:
                break
            keep, drop = pair
            if self._degree(drop) > self._degree(keep):
                keep, drop = drop, keep
            self.nodes[keep]["signal"] = self.nodes[keep]["signal"] or self.nodes[drop]["signal"]
            old = self.edges
            self.edges = []
            for e in old:
                a = keep if e["a"] == drop else e["a"]
                b = keep if e["b"] == drop else e["b"]
                self.edge(a, b, e["type"], e["name"])
        used = sorted({e["a"] for e in self.edges} | {e["b"] for e in self.edges})
        remap = {old: new for new, old in enumerate(used)}
        self.nodes = [dict(self.nodes[o], id=remap[o]) for o in used]
        for e in self.edges:
            e["a"], e["b"] = remap[e["a"]], remap[e["b"]]

    def _degree(self, n: int) -> int:
        return sum(1 for e in self.edges if n in (e["a"], e["b"]))

    def _split(self, i: int, j: int, p: tuple[float, float], snap: float) -> None:
        e, f = self.edges[i], self.edges[j]
        # A bend node of either road close by: move it to the crossing.
        target = None
        for road, other in ((f, e), (e, f)):
            for n in (road["a"], road["b"]):
                if self._degree(n) == 2 and math.dist(self.nodes[n]["p"], p) < snap:
                    target = (n, other)
                    break
            if target:
                break
        if target:
            n, other = target
            self.nodes[n]["p"] = [round(p[0], 2), round(p[1], 2)]
            self.edges.remove(other)
            self.edge(other["a"], n, other["type"], other["name"])
            self.edge(n, other["b"], other["type"], other["name"])
            return
        # A junction of the crossed road close by: the crossing road bends
        # through it (two junctions a few metres apart would be unbuildable).
        for road, other in ((f, e), (e, f)):
            for n in (road["a"], road["b"]):
                if math.dist(self.nodes[n]["p"], p) < snap:
                    self.edges.remove(other)
                    self.edge(other["a"], n, other["type"], other["name"])
                    self.edge(n, other["b"], other["type"], other["name"])
                    return
        n = self.node(p[0], p[1])
        for road in (e, f):
            self.edges.remove(road)
            self.edge(road["a"], n, road["type"], road["name"])
            self.edge(n, road["b"], road["type"], road["name"])


def _cross(a, b, c, d):
    """Proper crossing point of segments ab and cd (not at their ends)."""
    r = (b[0] - a[0], b[1] - a[1])
    s = (d[0] - c[0], d[1] - c[1])
    den = r[0] * s[1] - r[1] * s[0]
    if abs(den) < 1e-9:
        return None
    t = ((c[0] - a[0]) * s[1] - (c[1] - a[1]) * s[0]) / den
    u = ((c[0] - a[0]) * r[1] - (c[1] - a[1]) * r[0]) / den
    if 0.02 < t < 0.98 and 0.02 < u < 0.98:
        return (a[0] + r[0] * t, a[1] + r[1] * t)
    return None


def build() -> dict:
    net = Net()
    # The grid's lines (m). Column 3 and row 3 are the two avenues.
    xs = [-480.0, -335.0, -190.0, 40.0, 185.0, 330.0, 480.0]
    zs = [-380.0, -245.0, -112.0, 0.0, 128.0, 258.0, 380.0]
    AVE_COL, AVE_ROW = 3, 3

    def jitter(i: int, j: int) -> tuple[float, float]:
        # Old-town streets are not ruled: interior crossings wander a little;
        # the avenues and the outer ring stay straight.
        x, z = xs[i], zs[j]
        on_ring = i in (0, len(xs) - 1) or j in (0, len(zs) - 1)
        if i != AVE_COL and not on_ring:
            x += rng.uniform(-9.0, 9.0)
        if j != AVE_ROW and not on_ring:
            z += rng.uniform(-9.0, 9.0)
        return x, z

    signals = {(3, 3), (2, 3), (4, 3), (3, 1), (3, 5), (6, 3), (0, 3)}
    grid: dict[tuple[int, int], int] = {}
    for i in range(len(xs)):
        for j in range(len(zs)):
            x, z = jitter(i, j)
            grid[(i, j)] = net.node(x, z, (i, j), (i, j) in signals)

    names_ew = ["Tepa ko'cha", "Chilonzor ko'chasi", "Ko'kcha ko'chasi", "Bozor ko'chasi",
                "Mehnat ko'chasi", "Ariqbo'yi ko'chasi", "Janubiy ko'cha"]
    names_ns = ["G'arbiy ko'cha", "Tikuvchilar ko'chasi", "Qoratosh ko'chasi", "Navoiy shoh ko'chasi",
                "Do'stlik ko'chasi", "Chorsu ko'chasi", "Zarsoy sohili"]

    # Mahalla lanes: narrow streets in the quieter parts of the grid.
    lanes_ew = {(0, 1), (1, 1), (4, 5), (5, 5), (0, 5), (1, 5)}
    lanes_ns = {(1, 0), (1, 4), (5, 1), (5, 4)}
    # Missing links: the mahalla's big irregular blocks (and the bazaar's).
    skip_ew = {(1, 2), (4, 1), (2, 4)}
    skip_ns = {(5, 2), (2, 5)}

    for j in range(len(zs)):
        for i in range(len(xs) - 1):
            if (i, j) in skip_ew:
                continue
            kind = AVENUE if j == AVE_ROW else (LANE if (i, j) in lanes_ew else STREET)
            net.edge(grid[(i, j)], grid[(i + 1, j)], kind, names_ew[j])
    for i in range(len(xs)):
        for j in range(len(zs) - 1):
            if (i, j) in skip_ns:
                continue
            kind = AVENUE if i in (AVE_COL, len(xs) - 1) else (LANE if (i, j) in lanes_ns else STREET)
            net.edge(grid[(i, j)], grid[(i, j + 1)], kind, names_ns[i])

    # The old caravan road: a gently bent street from the west ring to the
    # bazaar avenue, cutting the grid diagonally (its crossings become
    # junctions at ~45 degrees in planarize()).
    a = grid[(0, 5)]
    b = grid[(2, 3)]
    pa = net.nodes[a]["p"]
    pb = net.nodes[b]["p"]
    bend = []
    for k in (1, 2, 3, 4, 5):
        t = k / 6.0
        x = pa[0] + (pb[0] - pa[0]) * t
        z = pa[1] + (pb[1] - pa[1]) * t - math.sin(t * math.pi) * 14.0
        bend.append((x, z))
    net.chain(bend, STREET, "Karvon yo'li", a, b)

    # A short lane into the middle of the big mahalla block west of the
    # mosque (a dead end with a turning circle).
    c = grid[(2, 2)]
    pc = net.nodes[c]["p"]
    end = net.node(pc[0] - 72.0, pc[1] + 4.0)
    net.edge(c, end, LANE, "Berk ko'cha")
    net.planarize()
    net.merge_close() # node ids change here: use coordinates below

    landmarks = [
        # Block north-east of the main junction: the bazaar and its dome.
        {"kind": "bazaar", "p": [112.0, -56.0], "name": "Eski bozor"},
        {"kind": "park", "p": [-262.0, 64.0], "name": "Bog'i Shamol"},
        {"kind": "school", "p": [258.0, 193.0], "name": "12-maktab"},
        {"kind": "mosque", "p": [-110.0, -180.0], "name": "Juma masjidi"},
        {"kind": "post", "p": [-60.0, 60.0], "name": "YPX posti"},
    ]
    river = {"x0": 520.0, "x1": 590.0}
    # On the bazaar avenue (row 3, not jittered) near the west ring, heading
    # east, in the kerb-side lane (driving on the right: +z of an eastward road).
    ax, az = xs[0], zs[AVE_ROW]
    return {
        "name": "Navkent - Eski shahar",
        "nodes": net.nodes,
        "edges": net.edges,
        "landmarks": landmarks,
        "river": river,
        # heading: degrees from +x towards +z (0 = east).
        "spawn": {"p": [ax + 60.0, az + 5.25], "heading": 0.0},
    }


def draw_debug(city: dict) -> None:
    from PIL import Image, ImageDraw

    widths = {AVENUE: 14.0, STREET: 7.0, LANE: 5.5}
    scale = 1.0
    w, h = 1300, 1000
    ox, oz = w / 2, h / 2
    img = Image.new("RGB", (w, h), (34, 40, 36))
    d = ImageDraw.Draw(img)
    river = city["river"]
    d.rectangle([river["x0"] * scale + ox, 0, river["x1"] * scale + ox, h], fill=(40, 80, 120))
    pts = {n["id"]: n["p"] for n in city["nodes"]}
    for e in city["edges"]:
        a, b = pts[e["a"]], pts[e["b"]]
        d.line([a[0] * scale + ox, a[1] * scale + oz, b[0] * scale + ox, b[1] * scale + oz],
               fill=(120, 120, 125), width=max(1, int(widths[e["type"]] * scale)))
    for n in city["nodes"]:
        x, z = n["p"][0] * scale + ox, n["p"][1] * scale + oz
        d.ellipse([x - 3, z - 3, x + 3, z + 3], fill=(230, 60, 50) if n["signal"] else (200, 200, 200))
    for lm in city["landmarks"]:
        x, z = lm["p"][0] * scale + ox, lm["p"][1] * scale + oz
        d.rectangle([x - 6, z - 6, x + 6, z + 6], outline=(240, 200, 60), width=2)
        d.text((x + 8, z - 6), lm["name"], fill=(240, 220, 120))
    s = city["spawn"]["p"]
    d.polygon([(s[0] * scale + ox + 8, s[1] * scale + oz), (s[0] * scale + ox - 5, s[1] * scale + oz - 5),
               (s[0] * scale + ox - 5, s[1] * scale + oz + 5)], fill=(80, 200, 255))
    DEBUG_PNG.parent.mkdir(parents=True, exist_ok=True)
    img.save(DEBUG_PNG)
    print("wrote", DEBUG_PNG)


def main() -> None:
    city = build()
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(city, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"wrote {OUT}: {len(city['nodes'])} nodes, {len(city['edges'])} edges")
    if "--debug" in sys.argv:
        draw_debug(city)


if __name__ == "__main__":
    main()
