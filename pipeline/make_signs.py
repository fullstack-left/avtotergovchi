"""The region's own sign faces -> game/assets/signs/<code>.png, then the atlas.

Codes are the Uzbek YHQ's (not the Russian GOST's): 5.22 / 5.23 settlement
start / end, 5.28 kilometre sign, 5.21 direction sign, 5.12 bus stop, 5.38
residential area, 5.41 photo and video, 5.43 radar (checked against the
AvtoSmart site's sign catalogue). Speed limits are repainted from the
official 3.24 face; the place boards are drawn in the catalogue's style; the
pictogram signs are the catalogue's own images. Names are fictional.

    py pipeline/make_signs.py        # faces + atlas.png / atlas.json
"""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SIGNS = ROOT / "game" / "assets" / "signs"
BOLD = "C:/Windows/Fonts/arialbd.ttf"
NARROW = "C:/Windows/Fonts/ARIALNB.TTF"
SERIF = "C:/Windows/Fonts/timesbd.ttf"
BLUE = (0, 85, 165)
RED = (200, 16, 30)
INK = (18, 18, 20)

# Settlements on the region map (pipeline/city/region_map.py uses the same keys).
PLACES = {"navkent": "NAVKENT", "tolzor": "TOLZOR", "kokterak": "KO\u02bbKTERAK", "oqariq": "OQARIQ",
          "gulobod": "GULOBOD"}


def _font(path: str, size: int) -> ImageFont.FreeTypeFont:
    try:
        return ImageFont.truetype(path, size)
    except OSError:
        return ImageFont.truetype(BOLD, size)


def _text(d: ImageDraw.ImageDraw, box: tuple[float, float, float, float], text: str, path: str, fill) -> None:
    """Largest size of `text` that fits `box`, centred in it."""
    x0, y0, x1, y1 = box
    size = int(y1 - y0)
    while size > 8:
        f = _font(path, size)
        b = d.textbbox((0, 0), text, font=f)
        if b[2] - b[0] <= x1 - x0 and b[3] - b[1] <= y1 - y0:
            break
        size -= 2
    f = _font(path, size)
    b = d.textbbox((0, 0), text, font=f)
    d.text(((x0 + x1) / 2 - (b[2] - b[0]) / 2 - b[0], (y0 + y1) / 2 - (b[3] - b[1]) / 2 - b[1]), text, font=f,
           fill=fill)


def speed(value: int) -> None:
    im = Image.open(SIGNS / "3.24.png").convert("RGBA")
    w, h = im.size
    d = ImageDraw.Draw(im)
    cx, cy = w / 2, h / 2
    r = w * 0.30
    d.ellipse((cx - r, cy - r * 0.95, cx + r, cy + r * 0.95), fill=(255, 255, 255, 255))
    span = 0.52 if value >= 100 else 0.44
    _text(d, (cx - w * span / 2, cy - h * 0.2, cx + w * span / 2, cy + h * 0.2), str(value), BOLD, INK + (255,))
    im.save(SIGNS / f"3.24-{value}.png", optimize=True)


def board(code: str, w: int, h: int, bg, border, lines: list[tuple[str, float]], stripe=None) -> None:
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    rad = int(min(w, h) * 0.06)
    d.rounded_rectangle((0, 0, w - 1, h - 1), rad, fill=bg + (255,))
    t = int(min(w, h) * 0.035)
    d.rounded_rectangle((t, t, w - 1 - t, h - 1 - t), rad - t, outline=border + (255,), width=t)
    y = t * 3
    total = sum(f for _, f in lines)
    avail = h - t * 6
    for text, frac in lines:
        lh = avail * frac / total
        _text(d, (t * 4, y + lh * 0.12, w - t * 4, y + lh * 0.88), text, BOLD, border + (255,))
        y += lh
    if stripe:
        d.line((t * 2, h - t * 2, w - t * 2, t * 2), fill=stripe + (255,), width=int(h * 0.09))
    im.save(SIGNS / f"{code}.png", optimize=True)


def km_plate(k: int) -> None:
    """5.28 kilometre sign: white figures on a small blue plate (as on the
    YHQ sign table)."""
    im = Image.new("RGBA", (300, 200), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, 299, 199), 22, fill=BLUE + (255,), outline=(255, 255, 255, 255), width=8)
    _text(d, (30, 30, 270, 170), str(k), BOLD, (255, 255, 255, 255))
    im.save(SIGNS / f"5.28-{k}.png", optimize=True)


def settlement(code: str, label: str, ended: bool) -> None:
    """5.22 / 5.23: the settlement's name, black serif capitals on white with a
    black rim; the end board struck through in red."""
    w, h = 640, 256
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, w - 1, h - 1), 18, fill=(252, 252, 252, 255))
    d.rounded_rectangle((10, 10, w - 11, h - 11), 12, outline=INK + (255,), width=9)
    _text(d, (40, 50, w - 40, h - 50), label, SERIF, INK + (255,))
    if ended:
        d.line((26, h - 26, w - 26, 26), fill=RED + (255,), width=22)
    im.save(SIGNS / f"{code}.png", optimize=True)


def direction(code: str, label: str, km: int) -> None:
    """5.21.1 direction sign: a blue arrow-shaped plate, the place and the
    distance."""
    w, h = 820, 220
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    pts = [(6, 6), (w - 120, 6), (w - 6, h / 2), (w - 120, h - 6), (6, h - 6)]
    d.polygon(pts, fill=(255, 255, 255, 255))
    inner = [(20, 20), (w - 128, 20), (w - 26, h / 2), (w - 128, h - 20), (20, h - 20)]
    d.polygon(inner, fill=BLUE + (255,))
    _text(d, (50, 40, w - 330, h - 40), label, BOLD, (255, 255, 255, 255))
    _text(d, (w - 300, 40, w - 150, h - 40), str(km), BOLD, (255, 255, 255, 255))
    im.save(SIGNS / f"{code}.png", optimize=True)


# The YHQ's own sign faces, from the AvtoSmart site's catalogue
# (variant-vision-quiz-main/public/data/belgilar.json + public/belgilar/).
SITE = Path.home() / "Desktop" / "variant-vision-quiz-main" / "public"
FROM_SITE = {"1.21": "1.21", "5.12": "5.12", "5.38": "5.38", "5.39": "5.39", "5.41": "5.41", "5.43": "5.43"}


def from_site() -> None:
    data = json.loads((SITE / "data" / "belgilar.json").read_text(encoding="utf-8"))
    found = {}
    for g in data:
        for it in g["items"]:
            c = it.get("code")
            if c in FROM_SITE and c not in found:
                found[c] = it["src"]
    for c, out in FROM_SITE.items():
        if c not in found:
            print("not in the site catalogue:", c)
            continue
        im = Image.open(SITE / found[c].lstrip("/")).convert("RGBA")
        # Trim the white margin round the plate.
        bbox = im.getbbox()
        if bbox:
            im = im.crop(bbox)
        im.save(SIGNS / f"{out}.png", optimize=True)


# Faces of earlier versions that used the Russian (GOST) numbering.
OBSOLETE = ["3.17.3", "8.23", "6.10-tolzor", "6.10-navkent", "5.16.1-bus"]


def main() -> None:
    for v in (20, 30, 50, 60, 70, 100):
        speed(v)
    for code in OBSOLETE + [f"6.13-{k}" for k in range(0, 13)] + [f"5.24-{k}" for k in PLACES]:
        for ext in (".png", ".png.import"):
            f = SIGNS / f"{code}{ext}"
            if f.exists():
                f.unlink()
    for key, label in PLACES.items():
        settlement(f"5.22-{key}", label, False)
        settlement(f"5.23-{key}", label, True)
    for k in range(0, 13):
        km_plate(k)
    direction("5.21-tolzor", "TOLZOR", 10)
    direction("5.21-navkent", "NAVKENT", 10)
    from_site()
    # The post's name board (blue, as the service's own boards) and the
    # methane station's pylon (a fictional brand).
    board("ypx-post", 960, 240, BLUE, (255, 255, 255), [("YOʻL PATRUL XIZMATI", 0.45), ("YPX POSTI", 0.55)])
    board("metan-board", 420, 560, (16, 120, 80), (255, 255, 255),
          [("NAVGAZ", 0.3), ("METAN", 0.3), ("AGTKSh", 0.18), ("24/7", 0.22)])
    meta_path = SIGNS / "signs.json"
    meta = json.loads(meta_path.read_text(encoding="utf-8")) if meta_path.exists() else {}
    meta = {k: v for k, v in meta.items() if (SIGNS / f"{k}.png").exists() or "file" not in v
            or (SIGNS / str(v["file"])).exists()}
    for p in sorted(SIGNS.glob("*.png")):
        code = p.stem
        if code != "atlas" and code not in meta:
            meta[code] = {"file": p.name}
    meta_path.write_text(json.dumps(meta, ensure_ascii=False, indent=1), encoding="utf-8")
    pack_atlas()


CELL = 256
PAD = 8
COLS = 8
INNER = CELL - 2 * PAD


def pack_atlas() -> None:
    """Every face in one texture (as the avtodrom's make_sign_atlas.py): all
    plates share one material."""
    import numpy as np

    codes = sorted(p.stem for p in SIGNS.glob("*.png") if p.stem != "atlas")
    rows = -(-len(codes) // COLS)
    W, H = COLS * CELL, rows * CELL
    atlas = np.zeros((H, W, 4), np.uint8)
    rects = {}
    for i, code in enumerate(codes):
        im = Image.open(SIGNS / f"{code}.png").convert("RGBA")
        k = INNER / max(im.size)
        w, h = max(1, round(im.width * k)), max(1, round(im.height * k))
        a = np.array(im.resize((w, h), Image.LANCZOS))
        a = np.pad(a, ((PAD, PAD), (PAD, PAD), (0, 0)), mode="edge")
        x0 = (i % COLS) * CELL + (INNER - w) // 2
        y0 = (i // COLS) * CELL + (INNER - h) // 2
        atlas[y0:y0 + h + 2 * PAD, x0:x0 + w + 2 * PAD] = a
        u0, v0 = x0 + PAD, y0 + PAD
        rects[code] = [u0 / W, v0 / H, (u0 + w) / W, (v0 + h) / H, w / h]
    Image.fromarray(atlas).save(SIGNS / "atlas.png", optimize=True)
    (SIGNS / "atlas.json").write_text(json.dumps({"size": [W, H], "rects": rects}, indent=0, sort_keys=True) + "\n")
    print(f"{len(codes)} signs -> atlas {W}x{H}")


if __name__ == "__main__":
    main()
