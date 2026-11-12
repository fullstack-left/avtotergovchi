"""The region's own sign faces -> game/assets/signs/<code>.png, then the atlas.

Speed limits are repainted from the official 3.24 face (as the avtodrom's
make_speed_signs.py does); the settlement boards (5.23.1 / 5.24.1), the
kilometre posts (6.13), the direction boards (6.10), the "photo-video
control" plate (8.23) and the post's "NAZORAT" sign (3.17.3) are drawn.
Names are the game's fictional places.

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


def km_post(k: int) -> None:
    im = Image.new("RGBA", (200, 260), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, 199, 259), 14, fill=(250, 250, 250, 255), outline=INK + (255,), width=8)
    _text(d, (20, 40, 180, 220), str(k), BOLD, INK + (255,))
    im.save(SIGNS / f"6.13-{k}.png", optimize=True)


def camera_plate() -> None:
    """8.23: photo-video control, a camera pictogram on a white plate."""
    im = Image.new("RGBA", (360, 240), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, 359, 239), 14, fill=(252, 252, 252, 255), outline=INK + (255,), width=8)
    d.rounded_rectangle((70, 70, 250, 180), 14, fill=INK + (255,))
    d.ellipse((120, 85, 200, 165), fill=(252, 252, 252, 255))
    d.ellipse((136, 101, 184, 149), fill=INK + (255,))
    d.rectangle((95, 52, 145, 72), fill=INK + (255,))
    d.polygon([(250, 100), (300, 75), (300, 175), (250, 150)], fill=INK + (255,))
    im.save(SIGNS / "8.23.png", optimize=True)


def control_sign() -> None:
    """3.17.3: stop for control (the post's sign), 'NAZORAT' on the prohibition ring."""
    s = 512
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse((4, 4, s - 4, s - 4), fill=RED + (255,))
    d.ellipse((60, 60, s - 60, s - 60), fill=(255, 255, 255, 255))
    d.rectangle((60, s / 2 - 52, s - 60, s / 2 + 52), fill=(255, 255, 255, 255))
    _text(d, (80, s / 2 - 46, s - 80, s / 2 + 46), "NAZORAT", NARROW, INK + (255,))
    im.save(SIGNS / "3.17.3.png", optimize=True)


def main() -> None:
    for v in (50, 60, 70, 100):
        speed(v)
    for key, label in PLACES.items():
        board(f"5.23-{key}", 640, 260, (252, 252, 252), INK, [(label, 1.0)])
        board(f"5.24-{key}", 640, 260, (252, 252, 252), INK, [(label, 1.0)], stripe=RED)
    for k in range(0, 13):
        km_post(k)
    # Direction boards on the approach to the villages' turnings (blue: an
    # ordinary road outside the town).
    board("6.10-tolzor", 720, 300, BLUE, (255, 255, 255), [("TOLZOR", 0.56), ("10 km", 0.44)])
    board("6.10-navkent", 720, 300, BLUE, (255, 255, 255), [("NAVKENT", 0.56), ("10 km", 0.44)])
    # The post's name board (blue, as the service's own boards) and the
    # methane station's pylon (a fictional brand).
    board("ypx-post", 960, 240, BLUE, (255, 255, 255), [("YO\u02bbL PATRUL XIZMATI", 0.45), ("YPX POSTI", 0.55)])
    board("metan-board", 420, 560, (16, 120, 80), (255, 255, 255),
          [("NAVGAZ", 0.3), ("METAN", 0.3), ("AGTKSh", 0.18), ("24/7", 0.22)])
    camera_plate()
    control_sign()
    meta_path = SIGNS / "signs.json"
    meta = json.loads(meta_path.read_text(encoding="utf-8")) if meta_path.exists() else {}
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
